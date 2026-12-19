extends "res://tests/test_base.gd"
## The pay-and-queue flag pull (Jamie, 2026-12-07): click a Barracks, click it
## again, then drag. The drag distance sets the count; the flag is planted empty,
## its orders are paid for and queued at that building, and its count rises as
## each soldier finishes training (the queue is stepped by hand here; nothing
## sleeps). The drag stops at what the building accepts now (free queue slots,
## stock, House room) and the status line says why. Dragging the flag back onto
## its own military building disbands it and refunds its queued orders.
##   godot --headless --path . -s res://tests/test_army_pull.gd

const PATH := "user://test_army_pull.cfg"
const FILE := "user://test_army_pull_save.json"
const Village := preload("res://scripts/village.gd")

var main: Node
var a                        ## Armies (untyped: this suite also fails cleanly on an old tree)
var blocked: Array = []      ## every action_blocked text seen (grid_view)


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	Village.forced = 0
	main = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.toolbar.deselect()
	a = main.armies
	main.view.action_blocked.connect(func(why): blocked.append(str(why)))
	await _tests()
	main.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	finish("army pull tests")


## A clear 6 x 2 block near the middle of the view: a 2x2 military building at
## its left edge, open ground to the right for the drag and the drop.
func find_spot() -> Vector2i:
	var b: Rect2i = main.model.bounds
	var mid := Vector2i(main.camera.cam / 16.0)
	for y in range(maxi(b.position.y + 1, mid.y - 8), mini(b.end.y - 4, mid.y + 12)):
		for x in range(maxi(b.position.x + 1, mid.x - 8), mini(b.end.x - 8, mid.x + 12)):
			var ok := true
			for dy in 2:
				for dx in 6:
					var c := Vector2i(x + dx, y + dy)
					if not main.model.is_free(c) or not main.army.walkable(c):
						ok = false
						break
				if not ok:
					break
			if ok:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


## Every resource uncapped at `n` (the stock bar is not what this suite tests).
func money(n: float) -> void:
	for r in main.economy.resources.ids:
		main.economy.resources.caps[r] = 1.0e9
		main.economy.resources.stock[r] = n


## Place a 2x2 military building on a clear block. {id, px (its centre), spot}.
func place(type: String) -> Dictionary:
	var spot := find_spot()
	check(spot != Vector2i(-1, -1), "a clear block for the " + type)
	var size: Vector2i = main.catalog.get_type(type).size
	main.model.place(type, spot, size)
	# Placing a building refreshes the storage caps; refunds must not be swallowed.
	for r in main.economy.resources.ids:
		main.economy.resources.caps[r] = 1.0e9
	return {"id": main.model.building_at(spot), "px": Vector2(spot) * 16.0 + Vector2(size) * 8.0, "spot": spot}


## The whole gesture: click the building once (arm + panel), then press it again
## and drag to `to_px`. Returns the new flag, or {} if the release made none.
func pull(b: Dictionary, to_px: Vector2) -> Dictionary:
	blocked.clear()
	click(MOUSE_BUTTON_LEFT, scr(b.px))
	check(main.view.get("armed_building") == int(b.id),
		"the first click arms building %d (%s)" % [b.id, str(main.view.get("armed_building"))])
	check(main.open_barracks == int(b.id), "and opens its training panel")
	var before: int = a.flags.size()
	drag(scr(b.px), scr(to_px))
	return a.flags[before] if a.flags.size() > before else {}


func queue_at(bid: int) -> Array:
	return main.barracks.queue_of(bid)


func drag(from: Vector2, to: Vector2) -> void:
	motion(from)
	button(MOUSE_BUTTON_LEFT, from, true)
	motion(from + (to - from) * 0.5)
	motion(to)
	button(MOUSE_BUTTON_LEFT, to, false)


func near(x: float, y: float, eps := 0.001) -> bool:
	return absf(x - y) <= eps


func stock(res: String) -> float:
	return float(main.economy.resources.stock[res])


func _tests() -> void:
	check(SaveGame.VERSION == 23, "save version is 23 (15 the construction sites; 16 the builder's load; 17 the builder count + crew, 18 the wolf, 19 its jobs and forms, 20 its orders, 21 its levels, 22 the weather's game_time, 23 the ruins)")
	check(a.free_count("melee") == 0 and a.free_count("ranged") == 0,
		"no free soldiers stand anywhere (a pull drafts nobody)")
	money(5000.0)
	main.economy.base_population = 200
	main.army.queue_max = 20

	# --- 1. Click, click, drag: 10 orders, one empty flag --------------------
	var b1 := place("barracks")
	var asked: int = a.size_for_distance(40.0)
	check(asked == 18, "40 px asks for 18 men (%d)" % asked)
	# The count curve is unchanged; the army's own cap is what stops it.
	var want: int = mini(asked, a.MAX_ARMY)
	check(want == 10 and asked > want,
		"one pull holds at most %d, however far the drag (%d asked)" % [want, asked])
	var food0 := stock("food")
	var wood0 := stock("wood")
	var reserved0: int = main.economy.reserved
	var f: Dictionary = pull(b1, b1.px + Vector2(40, 0))
	check(not f.is_empty(), "the second press and drag plants a flag")
	if f.is_empty():
		return
	var id := int(f.id)
	var drop: Vector2i = Vector2i(b1.spot.x + 3, b1.spot.y + 1)
	check(str(f.kind) == "melee", "a Barracks flag is Shieldmen (%s)" % f.kind)
	check(f.tile == drop, "it stands at the drop tile (%s vs %s)" % [f.tile, drop])
	check(a.count_of(id) == 0, "it starts empty (%d soldiers)" % a.count_of(id))
	check(a.pending_of(id) == want, "with %d orders pending (%d)" % [want, a.pending_of(id)])
	var q := queue_at(int(b1.id))
	check(q.size() == want, "the building queued %d orders (%d)" % [want, q.size()])
	check(q.all(func(item): return int(item.get("army", 0)) == id),
		"every order belongs to the flag")
	check(near(stock("food"), food0 - 7.0 * want, 0.01) and near(stock("wood"), wood0 - 5.0 * want, 0.01),
		"%d party costs were paid at once (%dF %dW)" % [want, int(food0 - stock("food")), int(wood0 - stock("wood"))])
	check(main.economy.reserved == reserved0 + want, "and %d places are held (%d)" % [want, main.economy.reserved])
	check(a.selected_id == id, "the new flag is selected")

	# --- 2. The count rises as the queue comes out ----------------------------
	main.barracks.tick(4.0)
	await frames(2)
	check(a.count_of(id) == 1 and a.pending_of(id) == want - 1,
		"one soldier trained: 1 up, %d pending" % a.pending_of(id))
	check(queue_at(int(b1.id)).size() == want - 1, "and one order left the queue")
	for i in 2:
		main.barracks.tick(4.0)
	await frames(2)
	check(a.count_of(id) == 3 and a.pending_of(id) == want - 3,
		"three trained: 3 up, %d pending" % a.pending_of(id))

	# --- 3. Drop it on its own Barracks: disband + refund the rest ------------
	var food1 := stock("food")
	var reserved1: int = main.economy.reserved
	var left := queue_at(int(b1.id)).size()
	check(left == want - 3, "%d orders still wait (%d)" % [want - 3, left])
	drag(scr(a.center_of(f.tile)), scr(b1.px))
	check(a.flag_of(id).is_empty(), "dragging the flag onto its Barracks disbands it")
	check(queue_at(int(b1.id)).is_empty(), "its queued orders are cancelled")
	check(main.economy.reserved == reserved1 - left, "their places are let go (%d)" % main.economy.reserved)
	check(near(stock("food"), food1 + 7.0 * left, 0.01),
		"and their cost is refunded (%dF back)" % int(stock("food") - food1))

	# --- 4. The drag stops at one army's own limit --------------------------
	# A pull is the only way to recruit, so it ignores the AI's 3-order queue
	# cap and fills a single army up to Armies.MAX_ARMY.
	money(5000.0)
	main.army.queue_max = 3
	var b2 := place("barracks")
	var f2: Dictionary = pull(b2, b2.px + Vector2(60, 0))
	check(not f2.is_empty() and a.pending_of(int(f2.id)) == a.MAX_ARMY,
		"a 51-man drag stops at one army's %d (%s)" % [a.MAX_ARMY,
			a.pending_of(int(f2.id)) if not f2.is_empty() else "no flag"])
	check(blocked.any(func(w): return w.contains("Queue")),
		"and the status line says the room is the limit (%s)" % str(blocked))
	check(queue_at(int(b2.id)).size() == a.MAX_ARMY, "%d orders were queued, no more" % a.MAX_ARMY)
	# ... and no flag grows past that cap, however far the ring is dragged out.
	var spare: Array = main.army.free_tiles_near(b2.spot, 12, [], null, 900, true)
	for t in spare:
		main.army.spawn("melee", t)
	check(a.free_count("melee") >= 10, "%d free Shieldmen stand ready to fill a flag" % a.free_count("melee"))
	check(a.resize(int(f2.id), 99) == a.MAX_ARMY,
		"resizing past the cap stops at one army's %d (%d)" % [a.MAX_ARMY, a.count_of(int(f2.id))])

	# --- 5. The drag stops at what the stock pays for -------------------------
	money(20.0)
	main.economy.resources.stock["wood"] = 500.0
	main.army.queue_max = 20
	var b3 := place("barracks")
	var f3: Dictionary = pull(b3, b3.px + Vector2(40, 0))
	check(not f3.is_empty() and a.pending_of(int(f3.id)) == 2,
		"20 Food pays for 2 Shieldmen, not 18 (%s)" % (a.pending_of(int(f3.id)) if not f3.is_empty() else "no flag"))
	check(blocked.any(func(w): return w.contains("pays for") or w.contains("Need")),
		"and the status line says the stock is the limit (%s)" % str(blocked))

	# --- 6. The drag stops at House room --------------------------------------
	var b4 := place("barracks")
	main.economy.base_population = main.economy.pop_used()
	var flags_before: int = a.flags.size()
	var f4: Dictionary = pull(b4, b4.px + Vector2(40, 0))
	check(f4.is_empty() and a.flags.size() == flags_before,
		"no House room: the drag makes no flag")
	check(blocked.any(func(w): return w.contains("House") or w.contains("pop")),
		"and the status line says House room is the limit (%s)" % str(blocked))

	# --- 7. Demolishing the building drops the flag's pending count ----------
	money(50.0)   # under the storage cap, so the refund is not swallowed by a full store
	main.economy.base_population = 200
	var b5 := place("barracks")
	var f5: Dictionary = pull(b5, b5.px + Vector2(40, 0))
	check(not f5.is_empty() and a.pending_of(int(f5.id)) > 0, "a flag with orders at the new Barracks")
	if not f5.is_empty():
		var id5 := int(f5.id)
		var food5 := stock("food")
		var reserved5: int = main.economy.reserved
		var q5 := queue_at(int(b5.id)).size()
		main.model.remove_at(b5.spot)
		check(a.flag_of(id5).is_empty(), "demolishing the Barracks drops the flag: its orders are gone")
		check(queue_at(int(b5.id)).is_empty(), "the queue is gone with the building")
		check(main.economy.reserved == reserved5 - q5, "its places are let go (%d)" % main.economy.reserved)
		check(near(stock("food"), food5 + 7.0 * q5, 0.01),
			"and its orders are refunded (%dF back)" % int(stock("food") - food5))

	# --- 8. Eight armies is the cap: the ninth flag is refused ----------------
	money(5000.0)
	main.economy.base_population = 200
	var spots9: Array = main.army.free_tiles_near(Vector2i(main.camera.cam / 16.0), 12, [], null, 900, true)
	while a.flags.size() < a.max_armies and not spots9.is_empty():
		var t: Vector2i = spots9.pop_front()
		if a.create_pending("melee", t, 1).is_empty():
			break
	check(a.flags.size() == a.max_armies, "%d armies stand (%d)" % [a.max_armies, a.flags.size()])
	check(a.can_create("melee") == "At most 8 armies", "the cap says so: %s" % a.can_create("melee"))
	var b6 := place("barracks")
	var before6: int = a.flags.size()
	var f6: Dictionary = pull(b6, b6.px + Vector2(40, 0))
	check(f6.is_empty() and a.flags.size() == before6,
		"the drag for a ninth flag makes none (%d armies)" % a.flags.size())
	check(blocked.any(func(w): return w == "At most 8 armies"),
		"and the status line says \"At most 8 armies\" (%s)" % str(blocked))

	# --- 9. Save carries pending; a v13 flag loads with 0 --------------------
	var st: Dictionary = a.save_state()
	var b2_flag: Dictionary = a.flag_of(int(f2.id))
	check(not b2_flag.is_empty() and int(st.flags.filter(func(x): return int(x.id) == int(f2.id))[0].pending) == a.MAX_ARMY,
		"the save carries the pending count")
	var m2: Node = await new_main()
	m2.set_process(false)
	m2.armies.load_state({"flags": [{"id": 7, "kind": "melee", "tile": Vector2i(4, 4), "colour": "c2493a"}], "next": 8})
	check(m2.armies.flag_of(7).has("pending") and int(m2.armies.pending_of(7)) == 0,
		"a version 13 flag (no pending key) loads with pending 0")
	m2.queue_free()
	await frames(2)
	cam = main.camera   # (new_main pointed the suite's camera at m2's, which is now freed)

