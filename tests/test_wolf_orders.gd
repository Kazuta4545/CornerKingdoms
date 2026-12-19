extends "res://tests/test_base.gd"
## Wolf orders (Jamie, 2026-12-14): the wolf is steered by its Den's jobs AND by
## clicks on the map, the way an army flag is ordered.
##  - Select: a left click / finger tap on the wolf (a ring under it), or the Den
##    panel's Command button. A click on the ground, a building or a flag, or Esc,
##    lets it go. It is never a soldier: army.selected_units() stays empty.
##  - Order: a right click / long press with the wolf selected, on
##      a rock or a grown tree  -> gather there, load after load, until the tree is
##                                 gone or the stock is full, then back to its job;
##      an enemy unit           -> attack it anywhere on the map (a camp's guard:
##                                 the wolf hunts that camp while the order runs);
##      a camp's building       -> wreck it;
##      a building site         -> help build it until it stands;
##      open ground             -> walk there and guard it `orders.guard_seconds`
##                                 (30 s), biting raiders that come near.
##    When the order is done it goes back to its Den job. Picking a job in the
##    panel, or its Back to job button, ends the order at once.
##  - Saved: an order in progress survives a save and a load (save version 20).
##  - Free will roams the town's land and up to `roam_beyond_land` (10) tiles past
##    the influence ring, never into a cave's or a camp's land.
## Real data: Glacier Teeth (data/maps), data/wolf.json, data/units.json.
##   godot --headless --path . -s res://tests/test_wolf_orders.gd

const Village := preload("res://scripts/village.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")
const TreesScript := preload("res://scripts/trees.gd")
const WolfScript := preload("res://scripts/wolf.gd")
const ConstructionScript := preload("res://scripts/construction.gd")
const PATH := "user://test_wolf_orders.cfg"
const FILE := "user://test_wolf_orders_save.json"
const MAP := "glacier_teeth"
const DEN := Vector2i(28, 42)
const DT := 0.1
const KEEP_AT := Vector2i(23, 39)

var m: Node
var wolf
var deaths: Array = []
var wolf_struck := 0


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Village.forced = 1
	WolfScript.forced = 0   # no dig by itself: the suite digs the Den where it wants it
	m = await fresh()
	if not _has_api():
		_end()
		return
	_test_data()
	await _test_select()
	await _test_gather_rock()
	await _test_attack()
	await _test_camp()
	await _test_move()
	await _test_job_ends_order()
	await _test_den_panel()
	await _test_save()
	await _test_roam()
	m.queue_free()
	await frames(2)
	await _test_build()
	await _test_gather_tree()
	await _test_phone()
	_end()


func _end() -> void:
	MapCatalog.pending_new = ""
	Village.forced = -1
	TreesScript.forced = -1
	WolfScript.forced = -1
	ConstructionScript.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	finish("wolf order tests")


func glacier_main() -> Node:
	MapCatalog.pending_new = MAP
	return await new_main()


## test_wolf_unit's fixture: a village game on Glacier Teeth stepped by hand, plenty
## of everything, the Keep at the start, caves / raids / research quiet, the Den at
## DEN and the wolf arrived.
func fresh() -> Node:
	var n: Node = await glacier_main()
	n.set_process(false)
	n.army.animate = false
	n.caves.set_process(false)
	n.raids.set_process(false)
	n.research.set_process(false)
	n.dungeons.set_process(false)
	n.territory.bonus = 60.0
	n.economy.base_storage = -1.0
	if n.town.trees != null:
		n.town.trees.clear()
	for r in n.economy.resources.ids:
		n.economy.resources.caps.erase(r)
		n.economy.resources.stock[r] = 5000.0
	check(n.economy.try_place(n.catalog.get_type("keep"), KEEP_AT) == "", "the Keep at the start")
	wolf = n.town.get("wolf")
	deaths.clear()
	n.army.unit_died.connect(func(u): deaths.append(u))
	wolf_struck = 0
	n.army.building_struck.connect(func(_id, src): if src.has("wolf"): wolf_struck += 1)
	m = n
	if wolf != null and wolf.dig_den(DEN):
		advance(60.0, func(): return not w().is_empty() and str(w().get("wtask", "")) != "arrive")
	if wolf != null:
		wolf.xp = 0.0
		wolf.level = 1
	return n


func _has_api() -> bool:
	var ok := wolf != null
	for f in ["select", "order_at", "clear_order", "order_text", "in_roam_area"]:
		ok = ok and wolf.has_method(f)
	check(ok, "wolf.gd has select / order_at / clear_order / order_text / in_roam_area")
	check(wolf != null and "order" in wolf and "selected" in wolf, "wolf.gd has `order` and `selected`")
	return ok and "order" in wolf


func advance(secs: float, stop: Callable = Callable()) -> bool:
	var n := roundi(secs / DT)
	for _i in n:
		m.town.tick(DT)
		m.army.step(DT)
		if stop.is_valid() and stop.call():
			return true
	return false


func w() -> Dictionary:
	return wolf.unit()


func put_wolf(tile: Vector2i) -> Dictionary:
	var u := w()
	u.pos = m.army.center_of(tile)
	u.goal = tile
	u.guard = tile
	u.path.clear()
	u.path_modes.clear()
	u.order = "idle"
	u.target = 0
	u.wtask = "idle"
	u.wt = 0.0
	u.hp = u.max_hp
	u.carry = ""
	u.carry_n = 0
	return u


func clear_enemies() -> void:
	for u in m.army.enemies():
		m.army.remove_unit(u)


func gap(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## The camera with world point `p` in the middle of the map rows.
func look_at(p: Vector2) -> void:
	cam.set_cam(Vector2i(p - Vector2(128, 100)))
	await frames(1)


## Left click on the wolf (the camera brought to it first).
func click_wolf() -> void:
	await look_at(w().pos)
	click(MOUSE_BUTTON_LEFT, scr(w().pos))
	await frames(1)


## Right click on world point `p` (the camera brought to it first).
func right_click(p: Vector2) -> void:
	await look_at(p)
	click(MOUSE_BUTTON_RIGHT, scr(p))
	await frames(1)


func tile_px(t: Vector2i) -> Vector2:
	return Vector2(t) * 16.0 + Vector2(8, 8)


func kind() -> String:
	return str(wolf.order.get("kind", ""))


## The nearest rock tile to `near` with a walkable tile beside it.
func rock_near(near: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	for y in m.model.height:
		for x in m.model.width:
			var t := Vector2i(x, y)
			if m.model.terrain_at(t) != "rock":
				continue
			var open := false
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if m.army.walkable(t + d):
					open = true
			var dist := Vector2(t).distance_to(Vector2(near))
			if open and dist < best_d:
				best_d = dist
				best = t
	return best


## A walkable, empty tile near `want` (spiral out).
func open_tile(want: Vector2i) -> Vector2i:
	var tiles: Array[Vector2i] = m.army.free_tiles_near(want, 1, [])
	return tiles[0] if not tiles.is_empty() else want


# --- 1. data -----------------------------------------------------------------------------

func _test_data() -> void:
	print("data: the order numbers in data/wolf.json")
	var o: Dictionary = wolf.cfg.get("orders", {})
	check(float(o.get("guard_seconds", 0.0)) == 30.0, "orders.guard_seconds 30 (Jamie: guard a while, ~30 s) (%s)" % o.get("guard_seconds"))
	check(float(o.get("pause_seconds", -1.0)) >= 0.0, "orders.pause_seconds: the breather between ordered loads (%s)" % o.get("pause_seconds"))
	check(int(wolf.cfg.get("roam_beyond_land", 0)) == 10, "roam_beyond_land 10 (Jamie: about 10 past the influence ring)")
	check(SaveGame.VERSION == 23, "save version 23 (20 the wolf's order, 21 its levels, 22 the weather's game_time, 23 the ruins) (%d)" % SaveGame.VERSION)


# --- 2. select ---------------------------------------------------------------------------

func _test_select() -> void:
	print("select: a click on the wolf picks it (never as a soldier); the ground, Esc or a flag let it go")
	put_wolf(DEN + Vector2i(-1, 3))
	advance(DT)
	put_wolf(DEN + Vector2i(-1, 3))
	check(not wolf.selected, "not selected at first")
	await click_wolf()
	check(wolf.selected, "a left click on the wolf selects it")
	check(m.view.inspect != null and m.view.inspect.kind == "wolf" and int(m.view.inspect.uid) == int(w().uid),
		"the clicked wolf is the inspected one (%s)" % str(m.view.inspect.kind if m.view.inspect != null else "-"))
	check(m.view.inspect != null and str(m.view.inspect.info().get("line", "")).contains(wolf.form_name()),
		"its info panel line names its job and form (%s)" % str(m.view.inspect.info().get("line", "") if m.view.inspect != null else ""))
	check(m.army.selected_units().is_empty(), "it is not a soldier: army.selected_units() stays empty")
	check(not m.den_panel.is_open(), "no panel opens")
	m._show_selection_status()
	var st: String = m.toolbar._status.text.to_lower()
	check(st.contains("wolf") and st.contains("right click"), "the status line says how to order it: '%s'" % m.toolbar._status.text)
	click(MOUSE_BUTTON_LEFT, scr(tile_px(DEN + Vector2i(-6, 8))))
	await frames(1)
	check(not wolf.selected, "a click on open ground lets it go")
	await click_wolf()
	key(KEY_ESCAPE)
	await frames(1)
	check(not wolf.selected and not m.menu.is_open(), "Esc lets it go (and opens no menu)")
	await click_wolf()
	await look_at(tile_px(KEEP_AT + Vector2i(1, 1)))   # (on the map, not under the stock bar)
	click(MOUSE_BUTTON_LEFT, scr(tile_px(KEEP_AT + Vector2i(1, 1))))
	await frames(1)
	check(not wolf.selected, "a click on a building lets it go")
	m.den_panel.close()
	# A soldier's flag: picking one lets the wolf go, and picking the wolf drops the flag.
	var s: Dictionary = m.army.spawn("melee", DEN + Vector2i(-5, 6))
	var f: Dictionary = m.armies.create_pending("melee", DEN + Vector2i(-5, 6), 1)
	s.army = int(f.id)
	m.armies.select(int(f.id))
	check(m.armies.selected_id == int(f.id), "(a flag selected)")
	await click_wolf()
	check(wolf.selected and m.armies.selected_id == 0, "a click on the wolf unselects the flag")
	m.armies.select(int(f.id))
	await frames(1)
	check(not wolf.selected, "picking a flag lets the wolf go")
	m.armies.clear_selection()
	m.army.remove_unit(s)
	m.armies.disband(int(f.id))
	# With nothing selected a right click orders nothing.
	put_wolf(DEN + Vector2i(-1, 3))
	await right_click(tile_px(DEN + Vector2i(-8, 6)))
	check(wolf.order.is_empty(), "a right click without the wolf selected gives it no order")


# --- 3. gather ---------------------------------------------------------------------------

func _test_gather_rock() -> void:
	print("gather: a right click on a rock: load after load of Stone from it, until the stock is full, then back to its job")
	wolf.set_job("free")
	var rock := rock_near(DEN)
	check(rock.x >= 0, "a rock tile on Glacier Teeth (%s)" % rock)
	var res: ResourceManager = m.economy.resources
	res.stock["stone"] = 5000.0
	res.stock["wood"] = 0.0   # free will would haul Wood (the scarcer): the order says Stone
	put_wolf(DEN + Vector2i(-1, 3))
	await click_wolf()
	await right_click(tile_px(rock))
	check(kind() == "gather" and Vector2i(wolf.order.get("tile", Vector2i(-1, -1))) == rock and str(wolf.order.get("res", "")) == "stone",
		"the order: gather Stone at %s (%s)" % [rock, str(wolf.order)])
	check(wolf.selected, "it stays selected after the order")
	var load: int = wolf.haul_load()
	var before := res.get_amount("stone")
	var srcs := {}
	var two := advance(300.0, func():
		if str(w().get("wtask", "")) == "gather":
			srcs[Vector2i(w().src)] = true
		return res.get_amount("stone") >= before + 2.0 * load)
	check(two, "two loads of Stone within 300 s (%d)" % int(res.get_amount("stone") - before))
	check(srcs.keys() == [rock], "every load from that rock (%s)" % str(srcs.keys()))
	check(res.get_amount("wood") == 0.0, "no Wood: the order, not free will")
	check(kind() == "gather", "the order still runs after two loads")
	check(m.model.terrain_at(rock) == "rock", "the rock is untouched")
	# The stock fills: the order ends and the wolf goes back to its job.
	res.caps["stone"] = res.get_amount("stone") + 1.0
	var done := advance(120.0, func(): return wolf.order.is_empty())
	check(done, "a full stock ends the order (%s)" % str(wolf.order))
	res.caps.erase("stone")
	res.stock["wood"] = 5000.0
	# A right click on a rock when the stock is full is refused.
	res.caps["stone"] = res.get_amount("stone")
	put_wolf(DEN + Vector2i(-1, 3))
	await click_wolf()
	await right_click(tile_px(rock))
	check(wolf.order.is_empty(), "with Stone full, gather is refused")
	check(m.toolbar._status.text.to_lower().contains("full"), "and the status line says why: '%s'" % m.toolbar._status.text)
	res.caps.erase("stone")


# --- 4. attack ---------------------------------------------------------------------------

func _test_attack() -> void:
	print("attack: a right click on a foe far beyond the Den's reach: the wolf runs there and kills it, then back to its job")
	wolf.set_job("gather")
	clear_enemies()
	m.economy.resources.stock["stone"] = 0.0
	var at := open_tile(DEN + Vector2i(-18, 12))
	var o: Dictionary = m.army.spawn("orc", at)
	o.stun = 9999.0   # a fixture: it waits where it is
	put_wolf(DEN + Vector2i(-1, 3))
	advance(10.0)
	check(int(o.hp) == int(o.max_hp), "free will leaves a foe %d tiles off alone" % gap(at, DEN))
	put_wolf(DEN + Vector2i(-1, 3))
	await click_wolf()
	await right_click(o.pos)
	check(kind() == "attack" and int(wolf.order.get("uid", 0)) == int(o.uid), "the order: attack it (%s)" % str(wolf.order))
	var dead := advance(90.0, func(): return not m.army.is_alive(o.uid))
	check(dead, "it is dead within 90 s")
	check(deaths.any(func(d): return int(d.uid) == int(o.uid) and int(d.get("last_hit_uid", 0)) == int(w().uid)), "the wolf's bite")
	check(wolf.order.is_empty(), "the order is done")
	var back := advance(60.0, func(): return ["fetch", "gather", "carry"].has(str(w().get("wtask", ""))))
	check(back, "back to its job: Gather (%s)" % w().get("wtask", ""))
	wolf.set_job("free")
	m.economy.resources.stock["stone"] = 5000.0


# --- 5. a camp: its guard, its building ----------------------------------------------------

func _test_camp() -> void:
	print("a camp: attacking its guard hunts that camp while the order runs; a right click on its building wrecks it")
	var camps = m.town.camps
	var c: Dictionary = camps.camps[0]
	for _i in 7:
		camps._build_next(c)
	var guard: Dictionary = camps.guards(c)[0]
	check(not wolf.may_hit(guard), "on Free, a camp guard is not the wolf's to bite")
	put_wolf(DEN + Vector2i(-1, 3))
	await click_wolf()
	await right_click(guard.pos)
	check(kind() == "attack" and int(wolf.order.get("uid", 0)) == int(guard.uid), "the order: attack the guard (%s)" % str(wolf.order))
	check(wolf.may_hit(guard) and wolf.hunts_camp(str(c.id)), "now it may bite the guard: it hunts that camp")
	var uid := int(w().uid)
	var bit := advance(90.0, func(): return int(guard.get("last_hit_uid", 0)) == uid or not m.army.is_alive(guard.uid))
	check(bit, "it reaches the guard and bites")
	wolf.clear_order()
	check(wolf.order.is_empty() and not wolf.may_hit(guard) and not wolf.hunts_camp(str(c.id)), "Back to job: the camp is no longer its prey")
	for g in camps.guards(c):
		m.army.remove_unit(g)   # (a fixture: the angry guards would drive it home to heal)
	clear_enemies()
	# A camp building.
	var bid := 0
	for p in c.get("built", []):
		var id: int = m.model.building_at(Vector2i(p.cell))
		if id != GridModel.NO_BUILDING:
			bid = id
			break
	check(bid != 0, "(the camp has a building)")
	var info: Dictionary = m.model.get_building(bid)
	put_wolf(DEN + Vector2i(-1, 3))
	await click_wolf()
	await right_click((Vector2(info.origin) + Vector2(info.size) / 2.0) * 16.0)
	check(kind() == "wreck" and int(wolf.order.get("id", 0)) == bid, "the order: wreck it (%s)" % str(wolf.order))
	wolf_struck = 0
	var hit := advance(120.0, func(): return wolf_struck > 0)
	check(hit, "it bites the camp building")
	wolf.clear_order()
	for g in camps.guards(c):
		m.army.remove_unit(g)
	clear_enemies()


# --- 6. move and guard ---------------------------------------------------------------------

func _test_move() -> void:
	print("move: a right click on open ground: it walks there, guards it ~30 s, bites a raider that comes, then goes back")
	wolf.set_job("free")
	clear_enemies()
	var spot := open_tile(DEN + Vector2i(-16, 10))
	put_wolf(DEN + Vector2i(-1, 3))
	await click_wolf()
	await right_click(tile_px(spot))
	check(kind() == "move" and Vector2i(wolf.order.get("tile", Vector2i(-1, -1))) == spot, "the order: go to %s (%s)" % [spot, str(wolf.order)])
	var there := advance(60.0, func(): return gap(m.army.tile_of(w()), spot) <= 1 and str(w().get("wtask", "")) == "guard")
	check(there, "it gets there within 60 s and guards it (%s, %s)" % [m.army.tile_of(w()), w().get("wtask", "")])
	advance(15.0)
	check(gap(m.army.tile_of(w()), spot) <= 1 and kind() == "move", "still there 15 s later (%s)" % m.army.tile_of(w()))
	var r: Dictionary = m.army.spawn("orc", spot + Vector2i(4, 0))
	r.stun = 9999.0
	var bit := advance(10.0, func(): return not m.army.is_alive(r.uid) or int(r.hp) < int(r.max_hp))
	check(bit, "a foe 4 tiles from the spot is bitten")
	advance(20.0, func(): return not m.army.is_alive(r.uid))
	var ends := advance(30.0, func(): return wolf.order.is_empty())
	check(ends, "the guard ends after ~30 s")
	var t: Vector2i = m.army.tile_of(w())
	advance(40.0)
	check(gap(m.army.tile_of(w()), spot) > 1 or gap(t, spot) > 1, "and it goes back to its own will")
	clear_enemies()
	# Water: refused.
	var water := Vector2i(-1, -1)
	for y in m.model.height:
		for x in m.model.width:
			if water.x < 0 and m.model.terrain_at(Vector2i(x, y)) == "water":
				water = Vector2i(x, y)
	if water.x >= 0:
		put_wolf(DEN + Vector2i(-1, 3))
		await click_wolf()
		await right_click(tile_px(water))
		check(wolf.order.is_empty(), "a right click on water gives no order")


# --- 7. a job ends an order ------------------------------------------------------------------

func _test_job_ends_order() -> void:
	print("the newest command wins: a job picked in the panel ends the order")
	put_wolf(DEN + Vector2i(-1, 3))
	await click_wolf()
	await right_click(tile_px(open_tile(DEN + Vector2i(-14, 8))))
	check(kind() == "move", "(an order to move)")
	wolf.set_job("gather")
	check(wolf.order.is_empty(), "picking Gather ends it")
	wolf.set_job("free")
	# Its death ends it as well.
	await right_click(tile_px(open_tile(DEN + Vector2i(-14, 8))))
	check(kind() == "move", "(a second order)")
	m.army.kill(w())
	check(wolf.order.is_empty() and not wolf.selected, "the wolf falls: no order, not selected")
	advance(float(wolf.cfg.respawn_seconds) + 60.0, func(): return not w().is_empty() and str(w().wtask) != "arrive")


# --- 8. the Den panel ------------------------------------------------------------------------

func _test_den_panel() -> void:
	print("the Den panel: Command selects the wolf; the order is shown with a Back to job button")
	var p = m.den_panel
	await look_at((Vector2(DEN) + Vector2.ONE) * 16.0)
	click(MOUSE_BUTTON_LEFT, scr((Vector2(DEN) + Vector2.ONE) * 16.0))
	await frames(2)
	check(p.is_open(), "(the Den panel is open)")
	check(p.get("command_button") != null and p.command_button.is_visible_in_tree(), "a Command button")
	check(p.get("back_button") != null, "a Back to job button")
	if p.get("command_button") == null or p.get("back_button") == null:
		return
	check(p.back_button.disabled, "Back to job is greyed out with no order")
	click_control(p.command_button)
	await frames(1)
	check(wolf.selected and not p.is_open(), "Command selects the wolf and closes the panel")
	await right_click(tile_px(open_tile(DEN + Vector2i(-12, 8))))
	check(kind() == "move", "(an order)")
	m._on_building_clicked(m.model.building_at(DEN))
	await frames(1)
	p.refresh()
	check(p.is_open() and not p.back_button.disabled, "the panel again: Back to job is live")
	check(p.status.text.begins_with("Order:"), "the last line shows the order: '%s'" % p.status.text)
	check(p.job_button("free").button_pressed, "the job stays marked (Free)")
	click_control(p.back_button)
	await frames(1)
	check(wolf.order.is_empty() and p.back_button.disabled, "Back to job ends it")
	p.close()


# --- 9. save and load --------------------------------------------------------------------------

func _test_save() -> void:
	print("save: an order in progress survives a save and a load")
	var rock := rock_near(DEN)
	m.economy.resources.stock["stone"] = 0.0
	put_wolf(DEN + Vector2i(-1, 3))
	await click_wolf()
	await right_click(tile_px(rock))
	advance(3.0)
	check(kind() == "gather", "(gathering)")
	check(SaveGame.write(FILE, m.collect_state()) == "", "saved mid-order")
	var doc = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	check(doc is Dictionary and int(doc.get("version", 0)) == 23, "as version 23 (20 the order, 21 its levels, 22 the weather's game_time, 23 the ruins)")
	var m2: Node = await glacier_main()
	m2.set_process(false)
	m2.army.animate = false
	m2.apply_save(SaveGame.read(FILE).state)
	var w2 = m2.town.wolf
	check(str(w2.order.get("kind", "")) == "gather" and Vector2i(w2.order.get("tile", Vector2i(-1, -1))) == rock and str(w2.order.get("res", "")) == "stone",
		"it loads gathering Stone at %s (%s)" % [rock, str(w2.order)])
	check(not w2.selected, "(a selection is not saved)")
	m2.queue_free()
	await frames(2)
	cam = m.camera
	# A move order with its guard time running.
	var spot := open_tile(DEN + Vector2i(-10, 8))
	await right_click(tile_px(spot))
	advance(60.0, func(): return str(w().get("wtask", "")) == "guard")
	advance(5.0)
	var left := float(wolf.order.get("guard", -1.0))
	check(kind() == "move" and left > 0.0 and left < 30.0, "(guarding, %.1f s left)" % left)
	check(SaveGame.write(FILE, m.collect_state()) == "", "saved while guarding")
	m2 = await glacier_main()
	m2.set_process(false)
	m2.army.animate = false
	m2.apply_save(SaveGame.read(FILE).state)
	w2 = m2.town.wolf
	check(str(w2.order.get("kind", "")) == "move" and Vector2i(w2.order.get("tile", Vector2i(-1, -1))) == spot \
		and absf(float(w2.order.get("guard", -1.0)) - left) < 0.2, "it loads guarding %s with %.1f s left (%s)" % [spot, left, str(w2.order)])
	m2.queue_free()
	await frames(2)
	cam = m.camera
	# A version 19 save (no "order"): no order.
	var st: Dictionary = wolf.save_state()
	check(st.has("order"), "(the wolf's save holds the order)")
	st.erase("order")
	wolf.load_state(st)
	check(wolf.order.is_empty(), "a save without an order loads with none")
	m.economy.resources.stock["stone"] = 5000.0
	wolf.clear_order()


# --- 10. free will roams the land and 10 tiles past it ----------------------------------------

func _test_roam() -> void:
	print("roam: free will wanders the town's land and up to 10 tiles past its ring, never onto a cave's or a camp's land")
	m.territory.bonus = 0.0   # the real ring
	m.economy.resources.caps["stone"] = 100.0
	m.economy.resources.caps["wood"] = 100.0
	m.economy.resources.stock["stone"] = 100.0
	m.economy.resources.stock["wood"] = 100.0   # nothing to haul
	wolf.set_job("free")
	clear_enemies()
	var beyond := int(wolf.cfg.get("roam_beyond_land", 10))
	var in_land := 0
	var keep: Vector2i = KEEP_AT + Vector2i(1, 1)
	check(wolf.in_roam_area(keep), "the Keep's tile is in the area")
	var far_out := Vector2i(keep.x, 2)
	check(not wolf.in_roam_area(far_out), "a cave row far past the ring is not (%s)" % far_out)
	var worst := [0.0]   # (a lambda gets a copy of a float, not the variable)
	var tiles := {}
	var bad := []
	put_wolf(DEN + Vector2i(-1, 3))
	advance(400.0, func():
		var t: Vector2i = m.army.tile_of(w())
		tiles[t] = true
		worst[0] = maxf(worst[0], Vector2(t).distance_to(Vector2(DEN) + Vector2.ONE))
		if not wolf.in_roam_area(t) and bad.size() < 3:
			bad.append(t)
		return false)
	check(bad.is_empty(), "never out of the area (%s)" % str(bad))
	check(worst[0] > float(wolf.cfg.home_radius) + 2.0, "it wanders further than the old 5 tiles round the Den (%.1f)" % worst[0])
	check(tiles.size() >= 12, "and it moves about (%d tiles)" % tiles.size())
	for t in tiles:
		if m.territory.is_inside(t):
			in_land += 1
	check(in_land > 0, "(some of it on the town's land: %d)" % in_land)
	# The area: within `beyond` tiles of the ring, never a cave's leash.
	var ok := true
	for s in m.territory.sources():
		var c: Vector2 = s[0]
		var r: float = s[1]
		var edge := Vector2i(Vector2(c.x, c.y + r + float(beyond) - 1.0).floor())
		var past := Vector2i(Vector2(c.x, c.y + r + float(beyond) + 3.0).floor())
		if m.model.bounds.has_point(edge) and not m.army.leash.values().any(func(L): return m.army._in_leash_area(L, Vector2(edge) * 16.0 + Vector2(8, 8))):
			ok = ok and wolf.in_roam_area(edge)
		if m.model.bounds.has_point(past):
			var near_other := false
			for s2 in m.territory.sources():
				if (Vector2(past) + Vector2(0.5, 0.5)).distance_to(s2[0]) <= float(s2[1]) + float(beyond) + 0.5:
					near_other = true
			ok = ok and (near_other or not wolf.in_roam_area(past))
	check(ok, "the area ends %d tiles past the ring" % beyond)
	var caves_ok := true
	for L in m.army.leash.values():
		var ct := Vector2i((L.center / 16.0).floor()) if not L.has("rect") else Vector2i((L.rect.get_center() / 16.0).floor())
		caves_ok = caves_ok and not wolf.in_roam_area(ct)
	check(caves_ok, "no cave's or camp's leash is in it")
	# Away (after an order far off) with nothing to do: it walks back into the area.
	var out := Vector2i(2, 20)
	for y in range(14, 30):
		if m.army.walkable(Vector2i(2, y)) and not wolf.in_roam_area(Vector2i(2, y)):
			out = Vector2i(2, y)
			break
	if not wolf.in_roam_area(out) and m.army.walkable(out):
		put_wolf(out)
		var home := advance(90.0, func(): return wolf.in_roam_area(m.army.tile_of(w())))
		check(home, "from %s it walks back into the area" % out)
	m.territory.bonus = 60.0
	for r in ["stone", "wood"]:
		m.economy.resources.caps.erase(r)
		m.economy.resources.stock[r] = 5000.0


# --- 11. help build -----------------------------------------------------------------------------

func _test_build() -> void:
	print("build: a right click on a site: the wolf carries what it lacks and builds it, then back to Free")
	ConstructionScript.forced = 1
	m = await fresh()
	cam = m.camera
	var con = m.town.construction
	check(con != null, "(construction on)")
	if con == null:
		ConstructionScript.forced = -1
		return
	con.set_wanted(0)   # no villager builder: the wolf alone
	wolf.set_job("free")
	var at := DEN + Vector2i(-7, 5)
	check(m.economy.try_place(m.catalog.get_type("house"), at) == "", "a House placed: a site")
	var site: int = m.model.building_at(at)
	advance(20.0)
	check(con.is_site(site), "free will leaves it (still a site)")
	put_wolf(DEN + Vector2i(-1, 3))
	await click_wolf()
	await right_click(tile_px(at))
	check(kind() == "build", "the order: help build (%s)" % str(wolf.order))
	var seen := {}
	var built := advance(240.0, func():
		seen[str(w().get("wtask", ""))] = true
		return not con.is_site(site))
	check(built and str(m.model.get_building(m.model.building_at(at)).get("type", "")) == "house", "the wolf built it (%s)" % str(seen.keys()))
	check(seen.has("load_up") and seen.has("build"), "store, then the work (%s)" % str(seen.keys()))
	advance(1.0)
	check(wolf.order.is_empty() and str(wolf.job) == "free", "the order is done: back to Free")
	m.queue_free()
	await frames(2)
	ConstructionScript.forced = -1


# --- 12. gather a tree until it is gone ---------------------------------------------------------

func _test_gather_tree() -> void:
	print("gather: a right click on a tree: one trip fells the whole tree for its full Wood, then back to its job")
	TreesScript.forced = 1
	m = await fresh()
	cam = m.camera
	if m.town.trees == null:
		check(false, "(trees on)")
		return
	m.town.trees.clear()
	var tree := DEN + Vector2i(-8, 4)
	check(m.town.trees.add_tree(tree), "one grown tree at %s" % tree)
	m.economy.resources.stock["wood"] = 5000.0
	m.economy.resources.stock["stone"] = 0.0   # free will would haul Stone
	put_wolf(DEN + Vector2i(-1, 3))
	await click_wolf()
	await right_click(tile_px(tree))
	check(kind() == "gather" and str(wolf.order.get("res", "")) == "wood", "the order: gather Wood (%s)" % str(wolf.order))
	var before: float = m.economy.resources.get_amount("wood")
	var got := advance(200.0, func(): return m.economy.resources.get_amount("wood") > before)
	check(got, "a load of Wood arrives")
	check(m.economy.resources.get_amount("stone") == 0.0, "(no Stone: the order, not free will)")
	check(is_equal_approx(m.economy.resources.get_amount("wood") - before, wolf.tree_wood()),
		"the full tree's Wood (%.2f)" % wolf.tree_wood())
	check(m.town.trees.tree_at(tree).is_empty(), "the whole tree is gone at once (the wolf felled it)")
	var ends := advance(60.0, func(): return wolf.order.is_empty())
	check(ends, "the tree is gone: the order ends")
	m.queue_free()
	await frames(2)
	TreesScript.forced = -1


# --- 13. the phone: a finger tap selects, a long press orders ---------------------------------

func touch(i: int, p: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = p
	e.pressed = pressed
	Input.parse_input_event(e)
	await frames(1)


func _test_phone() -> void:
	print("iPhone 13 portrait: a finger tap on the wolf selects it, a long press orders it")
	m = await fresh()
	cam = m.camera
	var plan := PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)
	root.size = Vector2i(256, plan.height)
	root.content_scale_size = Vector2i(256, plan.height)
	m.apply_phone_layout(plan)
	await frames(3)
	check(m.phone_deck.visible, "(the deck is shown)")
	put_wolf(DEN + Vector2i(-1, 3))
	await look_at(w().pos)
	var at := scr(w().pos)
	await touch(0, at, true)
	await touch(0, at, false)
	await frames(2)
	check(wolf.selected, "a finger tap on the wolf selects it")
	m._show_selection_status()
	check(m.toolbar._status.text.to_lower().contains("hold"), "the status line says hold (not right click): '%s'" % m.toolbar._status.text)
	var spot := open_tile(DEN + Vector2i(-6, 6))
	await look_at(tile_px(spot))
	var p := scr(tile_px(spot))
	await touch(0, p, true)
	await create_timer(0.7).timeout
	await touch(0, p, false)
	await frames(2)
	check(kind() == "move" and Vector2i(wolf.order.get("tile", Vector2i(-1, -1))) == spot, "a long press on the ground sends it there (%s)" % str(wolf.order))
	check(wolf.selected, "and it stays selected after the finger lifts")
	var rock := rock_near(DEN)
	m.economy.resources.stock["stone"] = 0.0
	await look_at(tile_px(rock))
	p = scr(tile_px(rock))
	await touch(0, p, true)
	await create_timer(0.7).timeout
	await touch(0, p, false)
	await frames(2)
	check(kind() == "gather" and str(wolf.order.get("res", "")) == "stone", "a long press on a rock: gather Stone (%s)" % str(wolf.order))
	# The deck's Cancel (drop_one) lets it go.
	check(m.drop_one(false, false) and not wolf.selected, "the deck's Cancel lets it go")
	m.queue_free()
	await frames(2)
