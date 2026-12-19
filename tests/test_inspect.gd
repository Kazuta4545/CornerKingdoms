extends "res://tests/test_base.gd"
## Dusk A-select (U5): click / tap anything to inspect it. Precedence, the ring
## colours, the info panel's text for every kind (and that it fits), HP digits
## only on the inspected / selected thing, the ghost chip and Reduce motion.
## Real data: data/maps/meadow.json, data/units.json, data/buildings.json,
## data/village.json, data/wolf.json. Village mode for the camps, the jobs and
## the wolf's Den; fixtures in the lower band (y 40-56).
##   godot --headless --path . -s res://tests/test_inspect.gd

const Village := preload("res://scripts/village.gd")
const WolfScript := preload("res://scripts/wolf.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")
const PATH := "user://test_inspect.cfg"
const MAP := "meadow"
const KEEP_AT := Vector2i(22, 40)
const DT := 0.1

var main: Node
var ins          ## main.view.inspect (scripts/inspect.gd)
var wolf
var house := 0
var farm := 0
var barracks := 0
var research := 0
var den := 0


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Village.forced = 1
	WolfScript.forced = 0
	main = await fresh()
	ins = main.view.get("inspect")
	check(ins != null and ins.has_method("info") and ins.has_method("_tick"),
		"view.inspect is the inspector (scripts/inspect.gd)")
	await _test_enemy()
	await _test_soldier()
	await _test_villager()
	await _test_building()
	await _test_panel_building()
	await _test_cave()
	await _test_camp()
	await _test_wolf()
	await _test_text_fits()
	await _test_ghost()
	await _test_phone()
	await _test_ground_and_closing()
	main.queue_free()
	await frames(2)
	Village.forced = -1
	WolfScript.forced = -1
	Look.reset()
	MapCatalog.pending_new = ""
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("inspect tests")


func place_building(n: Node, type_id: String, near: Vector2i) -> int:
	var t: Dictionary = n.catalog.get_type(type_id)
	for r in range(0, 16):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var at := near + Vector2i(dx, dy)
				if at.y < 38 or at.y > 60:
					continue
				if n.economy.try_place(t, at) == "":
					return n.model.building_at(at)
	return GridModel.NO_BUILDING


func advance(n: Node, secs: float, stop: Callable = Callable()) -> bool:
	var steps := roundi(secs / DT)
	for _i in steps:
		n.town.tick(DT)
		n.army.step(DT)
		if stop.is_valid() and stop.call():
			return true
	return false


## A village game on Meadow stepped by hand: a Keep, a House, a Farm, a
## Barracks, a Research building and a Wolf Den, plenty of stock, caves/raids
## quiet, one farmer at work and the wolf home.
func fresh() -> Node:
	MapCatalog.pending_new = MAP
	var n: Node = await new_main()
	n.set_process(false)
	n.army.animate = false
	n.caves.set_process(false)
	n.raids.set_process(false)
	n.research.set_process(false)
	n.dungeons.set_process(false)
	n.toolbar.deselect()
	n.territory.bonus = 60.0
	n.economy.base_storage = -1.0
	for r in n.economy.resources.ids:
		n.economy.resources.caps.erase(r)
		n.economy.resources.stock[r] = 5000.0
	check(n.economy.try_place(n.catalog.get_type("keep"), KEEP_AT) == "", "fixture: a Keep in the lower band")
	if n.economy.jobs != null:
		n.economy.jobs.pool = 20
	house = place_building(n, "house", Vector2i(27, 40))
	farm = place_building(n, "farm", Vector2i(27, 45))
	barracks = place_building(n, "barracks", Vector2i(19, 44))
	research = place_building(n, "research", Vector2i(30, 48))
	den = place_building(n, "wolf_den", Vector2i(19, 49))
	check(house != 0 and farm != 0 and barracks != 0 and research != 0 and den != 0,
		"fixture: House, Farm, Barracks, Research, Wolf Den (%d %d %d %d %d)" % [house, farm, barracks, research, den])
	if n.economy.jobs != null:
		n.economy.jobs.set_count("farmer", 1)
	n.view.walkers.replan()
	n.view.walkers.animate = false
	wolf = n.town.get("wolf")
	advance(n, 120.0, func(): return wolf != null and not wolf.unit().is_empty() \
		and str(wolf.unit().get("wtask", "")) != "arrive")
	n.armies.clear_selection()
	return n


func look_at(p: Vector2) -> void:
	cam.set_cam(Vector2i((p - Vector2(128, 100)).round()))
	await frames(1)


func click_world(p: Vector2, idx := MOUSE_BUTTON_LEFT) -> void:
	await look_at(p)
	click(idx, scr(p))
	await frames(2)


func centre_of_building(id: int) -> Vector2:
	var info: Dictionary = main.model.get_building(id)
	return Vector2(info.origin * 16) + Vector2(info.size * 16) / 2.0


func free_tile(near: Vector2i) -> Vector2i:
	var tiles: Array = main.army.free_tiles_near(near, 1, [], null, 400, true)
	return tiles[0] if not tiles.is_empty() else Vector2i(-1, -1)


func red() -> Color:
	return Color("b85934")   # palette red3


func gold() -> Color:
	return Color("cca82b")   # palette gold2


# --- the precedence per kind ------------------------------------------------------

func _test_enemy() -> void:
	if ins == null:
		check(false, "enemy: no inspector to click (scripts/inspect.gd not wired)")
		return
	main.armies.clear_selection()
	var t := free_tile(Vector2i(28, 44))
	var e: Dictionary = main.army.spawn("orc", t)
	var e2: Dictionary = main.army.spawn("orc", free_tile(Vector2i(30, 44)))
	e2.hp -= 2   # hurt, but not inspected: still no digits
	await click_world(e.pos)
	check(ins.is_active() and ins.kind == "unit" and int(ins.uid) == int(e.uid),
		"a click on an enemy inspects it (%s %s)" % [str(ins.kind), str(ins.uid)])
	check(ins.ring_color() == red(), "the enemy's ring is red (%s)" % str(ins.ring_color()))
	var info: Dictionary = ins.info()
	check(str(info.get("title", "")) == "Orc Warrior", "its name comes from units.json (%s)" % str(info.get("title", "")))
	check(str(info.get("hp", "")) == "HP %d/%d" % [e.hp, e.max_hp], "its HP line (%s)" % str(info.get("hp", "")))
	check(str(info.get("line", "")) == "Idle", "its line: '%s'" % str(info.get("line", "")))
	var shown: Array = main.army.units.filter(func(u): return main.army.shows_hp_text(u))
	check(shown.size() == 1 and int(shown[0].uid) == int(e.uid),
		"HP digits show on the inspected enemy only (%d shown; the hurt other one stays off)" % shown.size())
	check(int(main.army.inspect_uid) == int(e.uid), "the army's inspect_uid is the inspected unit")
	check(not e.selected and main.army.selected_units().is_empty() and main.armies.selected_id == 0,
		"inspecting never selects: no soldier, no flag")
	# A right click with nothing selected gives no order (today: nothing selected).
	var pos0: Vector2 = e.pos
	var ground := free_tile(Vector2i(29, 54))
	await click_world(main.army.center_of(ground), MOUSE_BUTTON_RIGHT)
	await click_world(e.pos, MOUSE_BUTTON_RIGHT)
	check(e.order == "idle" and int(e.target) == 0 and e.goal == t and e.pos.distance_to(pos0) < 0.01,
		"a right click while only the inspection is up moves nobody (%s, goal %s)" % [str(e.order), str(e.goal)])
	check(ins.is_active() and int(ins.uid) == int(e.uid), "and the inspection stays")
	# With soldiers selected a right click on the enemy still attacks it.
	var s: Dictionary = main.army.spawn("melee", free_tile(Vector2i(32, 46)))
	var f: Dictionary = main.armies.create("melee", Vector2i(32, 52), 1)
	check(not f.is_empty(), "a flag drafted the soldier")
	if not f.is_empty():
		main.armies.select(int(f.id))
		await frames(1)
		check(not ins.is_active(), "a flag selection lets the inspection go")
		check(main.army.shows_hp_text(s), "a flag-selected own soldier counts as selected and shows its digits")
		check(not main.army.shows_hp_text(e), "the inspected enemy's digits are off once it is no longer inspected")
		await click_world(e.pos, MOUSE_BUTTON_RIGHT)
		check(s.order == "attack" and int(s.target) == int(e.uid),
			"a right click with soldiers selected still attacks the enemy (%s -> %s)" % [str(s.order), str(s.target)])
		main.armies.disband(int(f.id))
	main.army.remove_unit(s)
	main.army.kill(e2)
	main.army.kill(e)


func _test_ghost() -> void:
	if ins == null:
		check(false, "ghost: no inspector")
		return
	Look.reset()
	var ho: Vector2 = centre_of_building(house)
	await click_world(ho)
	check(ins.is_active() and ins.kind == "building" and int(ins.building) == house, "(the House is inspected)")
	main.building_hp.damage(house, 10)
	var g: Dictionary = ins.ghost()
	check(not g.is_empty() and absf(float(g.get("frac", 0.0)) - 1.0) < 0.001 and float(g.get("age", 1.0)) == 0.0,
		"damage to the inspected building starts a ghost chip of the lost part (%s)" % str(g))
	await frames(1)
	check(str(ins.info().get("hp", "")) == "HP 30/40", "the panel's HP follows the damage (%s)" % str(ins.info().get("hp", "")))
	ins._tick(0.2)
	check(absf(float(ins.ghost().get("age", 9.0)) - 0.2) < 0.06,
		"the building's chip fades over 0.4 s (age %.2f)" % float(ins.ghost().get("age", 9.0)))
	ins._tick(0.3)
	check(ins.ghost().is_empty(), "and is gone after 0.4 s")
	# A unit: hurt the inspected enemy, not an uninspected one.
	main.armies.clear_selection()
	var e: Dictionary = main.army.spawn("orc", free_tile(Vector2i(29, 51)))
	await click_world(e.pos)
	main.army._fx_tick(0.0)   # the cosmetic tick saw it at full HP with its digits on
	main.army.damage(e, 3)
	main.army._fx_tick(0.0)
	var ug: Dictionary = main.army.ghost_of(e.uid) if main.army.has_method("ghost_of") else {}
	check(not ug.is_empty() and absf(float(ug.get("frac", 0.0)) - 1.0) < 0.001 and float(ug.get("age", 1.0)) == 0.0,
		"damage to the inspected unit starts a ghost chip (%s)" % str(ug))
	main.army._fx_tick(0.2)
	check(absf(float(main.army.ghost_of(e.uid).get("age", 9.0)) - 0.2) < 0.06,
		"the unit's chip fades over 0.4 s (age %.2f)" % float(main.army.ghost_of(e.uid).get("age", 9.0)))
	main.army._fx_tick(0.25)
	check(main.army.ghost_of(e.uid).is_empty(), "and is gone after 0.4 s")
	# Reduce motion: no ghost-chip fade (the bar just drops).
	Look.reduce_motion = true
	Look.revision += 1
	main.army._fx_tick(0.0)
	main.army.damage(e, 2)
	main.army._fx_tick(0.0)
	check(main.army.ghost_of(e.uid).is_empty(), "Reduce motion: no ghost chip on the unit")
	main.building_hp.damage(house, 5)
	check(ins.ghost().is_empty(), "Reduce motion: no ghost chip on the building")
	Look.reset()
	main.army.kill(e)


func _test_soldier() -> void:
	if ins == null:
		check(false, "own soldier: no inspector")
		return
	main.armies.clear_selection()
	var t := free_tile(Vector2i(29, 50))
	var s: Dictionary = main.army.spawn("melee", t)
	await click_world(s.pos)
	check(ins.kind == "unit" and int(ins.uid) == int(s.uid), "a click on an own soldier inspects it")
	check(ins.ring_color() == gold(), "the own soldier's ring is gold (%s)" % str(ins.ring_color()))
	var info: Dictionary = ins.info()
	check(str(info.get("title", "")) == "Shieldman" and str(info.get("hp", "")) == "HP %d/%d" % [s.hp, s.max_hp],
		"Shieldman and its HP (%s / %s)" % [str(info.get("title", "")), str(info.get("hp", ""))])
	check(not s.selected and main.army.selected_units().is_empty(),
		"an own soldier inspected by a click is not selected for orders")
	var goal0: Vector2i = s.goal
	var g := free_tile(Vector2i(24, 55))
	await click_world(main.army.center_of(g), MOUSE_BUTTON_RIGHT)
	check(s.order == "idle" and s.goal == goal0, "a right click while only the inspection is up gives it no order")
	main.army.kill(s)


func _test_villager() -> void:
	if ins == null:
		check(false, "villager: no inspector")
		return
	var w := {}
	for x in main.view.walkers.walkers:
		if int(x.work) == farm:
			w = x
			break
	check(not w.is_empty(), "a villager of the Farm exists (%d walkers)" % main.view.walkers.walkers.size())
	if w.is_empty():
		return
	# Stand it on the Farm's own tile: a villager wins over a building that does
	# nothing on a click today.
	var fo: Vector2i = main.model.get_building(farm).origin
	w.pos = main.army.center_of(fo)
	w.wait = 0.0
	main.armies.clear_selection()
	await click_world(w.pos)
	check(ins.kind == "villager" and ins.ring_color() == gold(),
		"a click on a villager (on the Farm's tile) inspects the villager, gold ring (%s)" % str(ins.kind))
	var info: Dictionary = ins.info()
	check(str(info.get("title", "")) == "Villager" and str(info.get("hp", "")) == "" and str(info.get("line", "")) == "Walking",
		"Villager, no HP, Walking ('%s' / '%s' / '%s')" % [str(info.get("title", "")), str(info.get("hp", "")), str(info.get("line", ""))])
	check(int(ins.digit_building()) == 0, "the Farm under the villager gets no building digits")
	w.wait = 2.0
	await frames(2)
	check(str(ins.info().get("line", "")) == "Idle", "a standing villager says Idle ('%s')" % str(ins.info().get("line", "")))
	var back0: bool = bool(w.back)
	await click_world(w.pos, MOUSE_BUTTON_RIGHT)
	check(bool(w.back) == back0 and main.army.selected_units().is_empty(),
		"a right click on a villager gives no order")
	w.wait = 0.0


func _test_building() -> void:
	if ins == null:
		check(false, "building: no inspector")
		return
	main.armies.clear_selection()
	await click_world(centre_of_building(house))
	check(ins.kind == "building" and int(ins.building) == house and not ins.opened,
		"a click on a House (no panel) inspects it (%s %d)" % [str(ins.kind), int(ins.building)])
	check(ins.ring_color() == gold(), "the own building's ring is gold (%s)" % str(ins.ring_color()))
	var info: Dictionary = ins.info()
	check(str(info.get("title", "")) == "House" and str(info.get("hp", "")) == "HP 40/40" and str(info.get("line", "")) == "Houses 4",
		"House, HP 40/40, Houses 4 ('%s' / '%s' / '%s')" % [str(info.get("title", "")), str(info.get("hp", "")), str(info.get("line", ""))])
	check(int(ins.digit_building()) == house, "the inspected building is the one that gets HP digits")
	check(int(main.army.inspect_uid) == 0, "no unit digits while a building is inspected")
	# The panel shows the same text.
	var p = ins.panel
	await frames(1)
	check(p != null and p.visible and p.title_label.text == "House" and p.hp_label.text == "HP 40/40" and p.line_label.text == "Houses 4",
		"the info panel shows the name, HP and line (%s / %s / %s)" % [str(p.title_label.text if p else ""), str(p.hp_label.text if p else ""), str(p.line_label.text if p else "")])
	# The Farm: workers and output per minute (one farmer at work, 0.5 Food/s).
	await click_world(centre_of_building(farm))
	info = ins.info()
	check(str(info.get("title", "")) == "Farm" and str(info.get("line", "")) == "Workers 1/1  +30 Food/min",
		"a producing building: workers n/m and output per minute ('%s')" % str(info.get("line", "")))
	# The Barracks without its panel interaction detail (its own test below).


func _test_panel_building() -> void:
	if ins == null:
		check(false, "panel building: no inspector")
		return
	# Barracks: the click opens it as today (roof flag armed) + ring + digits while opened.
	await click_world(centre_of_building(barracks))
	check(int(main.open_barracks) == barracks, "clicking the Barracks opens it as today (%d)" % int(main.open_barracks))
	check(ins.kind == "building" and int(ins.building) == barracks and ins.opened, "the opened Barracks is the inspected one")
	check(ins.ring_color() == gold() and int(ins.digit_building()) == barracks, "the opened Barracks gets the gold ring and HP digits")
	check(ins.info().is_empty() and ins.panel != null and not ins.panel.visible, "no info panel for a building with its own panel")
	var g := free_tile(Vector2i(24, 55))
	await click_world(main.army.center_of(g))
	check(int(main.open_barracks) == GridModel.NO_BUILDING, "a click on open ground closes the Barracks row as today")
	check(not ins.is_active() and int(ins.digit_building()) == 0 and not ins.panel.visible, "and clears the inspection")
	# Research panel.
	await click_world(centre_of_building(research))
	check(main.research_panel.is_open(), "clicking the Research building opens its panel as today")
	check(ins.kind == "building" and int(ins.building) == research and ins.opened and int(ins.digit_building()) == research,
		"Research: ring and digits while opened")
	main.research_panel.close()
	await frames(2)
	check(not ins.is_active(), "closing its panel lets the opened building go")
	# Wolf Den panel.
	await click_world(centre_of_building(den))
	check(main.den_panel.is_open() and ins.kind == "building" and int(ins.building) == den and ins.opened,
		"the Wolf Den opens its panel and is the inspected one (%s)" % str(main.den_panel.is_open()))
	main.den_panel.close()
	await frames(2)
	check(not ins.is_active(), "closing the Den panel clears the inspection")


func _test_cave() -> void:
	if ins == null:
		check(false, "cave: no inspector")
		return
	main.armies.clear_selection()
	var c: Dictionary = main.caves.caves[0]
	var p := Vector2(c.tile * 16) + Vector2(16, 16)
	await click_world(p)
	check(ins.kind == "cave" and str(ins.cave_id) == str(c.id), "a click on a cave inspects it (%s %s)" % [str(ins.kind), str(ins.cave_id)])
	check(ins.ring_color() == red(), "the cave's ring is red (%s)" % str(ins.ring_color()))
	var info: Dictionary = ins.info()
	check(str(info.get("title", "")) == str(c.name), "the cave's name from the map file (%s)" % str(info.get("title", "")))
	var waves: int = c.waves.size()
	var want_line := "Wave %d of %d" % [mini(int(c.wave) + 1, waves), waves]
	check(str(info.get("hp", "")) == "" and str(info.get("line", "")) == want_line,
		"the cave's line ('%s', wanted '%s')" % [str(info.get("line", "")), want_line])


func _test_camp() -> void:
	if ins == null:
		check(false, "camp: no inspector")
		return
	var cs = main.town.get("camps")
	check(cs != null and not cs.camps.is_empty(), "village mode placed a camp")
	if cs == null or cs.camps.is_empty():
		return
	var c: Dictionary = cs.camps[0]
	var p := Vector2(c.origin * 16) + Vector2(16, 16)
	main.armies.clear_selection()
	await click_world(p)
	check(ins.kind == "camp" and str(ins.camp_id) == str(c.id), "a click on the camp hall inspects the camp (%s %s)" % [str(ins.kind), str(ins.camp_id)])
	check(ins.ring_color() == red(), "the camp's ring is red (%s)" % str(ins.ring_color()))
	var info: Dictionary = ins.info()
	check(str(info.get("title", "")) == str(c.name), "the camp's name from village.json (%s)" % str(info.get("title", "")))
	check(str(info.get("hp", "")) == "" and str(info.get("line", "")) == "6 guards left",
		"the camp's line: its guards left ('%s', %d alive)" % [str(info.get("line", "")), cs.guards(c).size()])
	var orders: Array = cs.guards(c).map(func(u): return str(u.order))
	await click_world(p, MOUSE_BUTTON_RIGHT)
	check(cs.guards(c).map(func(u): return str(u.order)) == orders and main.army.selected_units().is_empty(),
		"a right click on a camp gives no order")


func _test_wolf() -> void:
	if ins == null or wolf == null:
		check(false, "wolf: no inspector or no wolf")
		return
	var u: Dictionary = wolf.unit()
	check(not u.is_empty(), "the wolf is home")
	if u.is_empty():
		return
	var t := free_tile(Vector2i(22, 52))
	u.pos = main.army.center_of(t)
	u.goal = t
	u.guard = t
	u.path.clear()
	u.path_modes.clear()
	u.order = "idle"
	u.target = 0
	u.wtask = "idle"
	u.wt = 0.0
	if wolf.selected:
		wolf.select(false)
	main.armies.clear_selection()
	await frames(2)
	await click_world(u.pos)
	check(wolf.selected, "a click on the wolf still selects it")
	check(ins.kind == "wolf" and int(ins.uid) == int(u.uid), "and inspects it (%s)" % str(ins.kind))
	check(ins.ring_color() == gold(), "the wolf's ring is gold (%s)" % str(ins.ring_color()))
	var info: Dictionary = ins.info()
	check(str(info.get("title", "")) == wolf.form_name() and str(info.get("title", "")) == "Grey Elder",
		"the wolf's name is its form (%s)" % str(info.get("title", "")))
	check(str(info.get("hp", "")) == "HP %d/%d" % [u.hp, u.max_hp], "the wolf's HP (%s)" % str(info.get("hp", "")))
	check(str(info.get("line", "")).contains(str(wolf.job).capitalize()) and str(info.get("line", "")).contains(wolf.form_name()),
		"the wolf's line: its job and form ('%s')" % str(info.get("line", "")))
	check(int(main.army.inspect_uid) == int(u.uid) and main.army.shows_hp_text(u), "the wolf's digits while inspected")
	var dest := free_tile(Vector2i(26, 54))
	await click_world(main.army.center_of(dest), MOUSE_BUTTON_RIGHT)
	check(str(wolf.order.get("kind", "")) == "move", "a right click still orders the wolf (%s)" % str(wolf.order))
	wolf.select(false)
	await frames(2)
	check(not ins.is_active() and not ins.panel.visible, "letting the wolf go closes the inspection")


# --- the info panel's text fits (256 x 256 and the phone portrait) ---------------

func panel_ok(label: String) -> bool:
	await frames(2)
	if not ins.is_active() or ins.panel == null:
		check(false, "%s: nothing inspected to show" % label)
		return false
	var p = ins.panel
	var r: Rect2 = p.get_global_rect()
	var bottom: float = float(main.map_bottom())
	var inside: bool = p.visible and r.position.x >= 0.0 and r.position.y >= 0.0 \
		and r.end.x <= 256.5 and r.end.y <= bottom + 0.5
	var text_ok := true
	for l in [p.title_label, p.hp_label, p.line_label]:
		if l.visible and l.text != "" and l.get_combined_minimum_size().x > p.size.x - 2.0:
			text_ok = false
	var min_w: float = p.get_combined_minimum_size().x
	var good: bool = inside and text_ok and min_w <= 250.0
	check(good, "%s: panel %s inside the map (bottom %s), text fits, min width %.0f, text '%s' / '%s' / '%s'" % [
		label, str(r), str(bottom), min_w, p.title_label.text, p.hp_label.text, p.line_label.text])
	return good


func _test_text_fits() -> void:
	if ins == null:
		check(false, "text fits: no inspector")
		return
	main.armies.clear_selection()
	var e: Dictionary = main.army.spawn("orc", free_tile(Vector2i(30, 42)))
	await click_world(e.pos)
	await panel_ok("enemy")
	var s: Dictionary = main.army.spawn("melee", free_tile(Vector2i(31, 44)))
	await click_world(s.pos)
	await panel_ok("own soldier")
	await click_world(centre_of_building(house))
	await panel_ok("house")
	await click_world(centre_of_building(farm))
	await panel_ok("farm")
	var c: Dictionary = main.caves.caves[0]
	await click_world(Vector2(c.tile * 16) + Vector2(16, 16))
	await panel_ok("cave")
	var cs = main.town.get("camps")
	if cs != null and not cs.camps.is_empty():
		var camp: Dictionary = cs.camps[0]
		await click_world(Vector2(camp.origin * 16) + Vector2(16, 16))
		await panel_ok("camp")
	if wolf != null and not wolf.unit().is_empty():
		var u: Dictionary = wolf.unit()
		var t := free_tile(Vector2i(22, 52))
		u.pos = main.army.center_of(t)
		u.goal = t
		u.guard = t
		u.path.clear()
		u.wtask = "idle"
		u.wt = 0.0
		if not wolf.selected:
			wolf.select(true)
			await frames(1)
		else:
			await click_world(u.pos)
		await panel_ok("wolf")
		wolf.select(false)
		await frames(1)
	main.army.kill(e)
	main.army.kill(s)


# --- phone: a tap inspects, the panel stays in the map area above the deck ------

func phone_tap(p: Vector2) -> void:
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.position = p
	down.pressed = true
	Input.parse_input_event(down)
	await frames(1)
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.position = p
	up.pressed = false
	Input.parse_input_event(up)
	await frames(2)


func _test_phone() -> void:
	if ins == null:
		check(false, "phone: no inspector")
		return
	var plan: Dictionary = PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)
	root.size = Vector2i(256, int(plan.height))
	root.content_scale_size = Vector2i(256, int(plan.height))
	main.apply_phone_layout(plan)
	await frames(3)
	check(main.phone_plan.get("on", false), "iPhone 13 portrait layout on (%d px tall)" % int(plan.height))
	main.armies.clear_selection()
	var pworld: Vector2 = centre_of_building(house)
	await look_at(pworld)
	await phone_tap(scr(pworld))
	check(ins.is_active() and ins.kind == "building" and int(ins.building) == house,
		"a phone tap inspects the House (%s)" % str(ins.kind))
	await frames(2)
	var r: Rect2 = ins.panel.get_global_rect()
	check(ins.panel.visible and r.position.x >= 0.0 and r.position.y >= 0.0 and r.end.x <= 256.5 and r.end.y <= 256.5,
		"phone portrait: the panel sits inside the map area above the deck (%s)" % str(r))
	var deck_r: Rect2 = main.phone_deck.get_global_rect()
	check(main.phone_deck.visible and r.end.y <= deck_r.position.y + 0.5,
		"never over the phone deck (panel ends %s, deck starts %s)" % [str(r.end.y), str(deck_r.position.y)])
	var stock_r: Rect2 = main.stock_label.get_global_rect()
	var hud_r: Rect2 = main.hud.get_global_rect()
	check(not r.intersects(stock_r) and not r.intersects(hud_r),
		"never over the stock bar or the minimap/HUD (%s vs %s / %s)" % [str(r), str(stock_r), str(hud_r)])
	# Back to the corner desktop canvas.
	root.size = Vector2i(256, 256)
	root.content_scale_size = Vector2i(256, 256)
	main.apply_phone_layout({"on": false, "scale": 1, "height": 256, "deck": 0, "button": 0, "columns": 0, "grid_rows": 0})
	await frames(2)


# --- open ground clears; dying / demolished / Esc-menu closes --------------------

func _test_ground_and_closing() -> void:
	if ins == null:
		check(false, "ground: no inspector")
		return
	main.armies.clear_selection()
	await click_world(centre_of_building(house))
	check(ins.is_active(), "(the House is inspected)")
	var g := free_tile(Vector2i(24, 56))
	await click_world(main.army.center_of(g))
	check(not ins.is_active() and not ins.panel.visible, "a click on open ground clears the inspection and hides the panel")
	# The thing dies: the panel closes.
	var e: Dictionary = main.army.spawn("orc", free_tile(Vector2i(31, 52)))
	await click_world(e.pos)
	check(ins.is_active() and int(ins.uid) == int(e.uid), "(enemy inspected)")
	main.army.kill(e)
	await frames(2)
	check(not ins.is_active() and not ins.panel.visible, "the info panel closes when the thing dies")
	# Demolished: the panel closes.
	await click_world(centre_of_building(house))
	check(ins.is_active() and int(ins.building) == house, "(the House inspected again)")
	var ho: Vector2i = main.model.get_building(house).origin
	check(main.economy.try_remove(ho) == "", "the House is demolished")
	await frames(2)
	check(not ins.is_active() and not ins.panel.visible, "the info panel closes when the building is demolished")
	house = 0
	# The Esc menu opening closes it.
	await click_world(centre_of_building(farm))
	check(ins.is_active(), "(the Farm inspected)")
	main.open_menu()
	await frames(2)
	main.menu.close()
	await frames(2)
	check(not ins.is_active() and not ins.panel.visible, "opening the pause menu (Esc) closes the inspection")
