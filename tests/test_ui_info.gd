extends "res://tests/test_base.gd"
## "How do I get villagers?" + impressiveness on screen (village mode):
##   godot --headless --path . -s res://tests/test_ui_info.gd
## Jobs.arrival_status for every reason and the ok case, the People panel's
## "Next villager in N s" / reason line (and that it fits the panel), "+N
## Impressiveness" in a type's info box and "Imp +N" on a placed building, the
## "+N Imp" float text on placement (appears, then frees itself), and the
## Houses hint.

const CatalogScript := preload("res://scripts/building_catalog.gd")
const GridModelScript := preload("res://scripts/grid_model.gd")
const EconomyScript := preload("res://scripts/economy.gd")
const Village := preload("res://scripts/village.gd")
const PATH := "user://test_ui_info.cfg"

var cat: BuildingCatalog
var main: Node


func near(a: float, b: float) -> bool:
	return is_equal_approx(snappedf(a, 0.001), snappedf(b, 0.001))


func _initialize() -> void:
	cat = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	_test_arrival_status()
	Village.forced = 1
	main = await new_main()
	rich(main)
	await _test_panel_line()
	await _test_type_info()
	await _test_float_text()
	await _test_hint()
	main.free()
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("ui info tests")


## A plain city: `pool` villagers, `base_pop` free population (0 = no Houses at
## all), plenty of everything. No scene needed.
func fresh(pool: int, base_pop: int) -> Economy:
	var m := GridModelScript.new(cat.grid_size.x, cat.grid_size.y)
	var e: Economy = EconomyScript.new(m, cat)
	e.base_population = base_pop
	for r in ["wood", "stone", "food", "gold"]:
		e.resources.add(r, 500.0)
	e.jobs = Jobs.new(m, cat)
	e.jobs.pool = pool
	e.jobs.founded = true
	# A Farm with its farmer: Food for one more mouth (jobs' immigration check
	# needs a surplus, not just a full storehouse).
	check(e.try_place(cat.get_type("farm"), Vector2i(20, 20)) == "", "test city: Farm placed")
	e.jobs.set_count("farmer", 1)
	return e


func rich(m: Node) -> void:
	for r in ["food", "wood", "stone", "gold"]:
		m.economy.resources.caps.erase(r)
		m.economy.resources.stock[r] = 5000.0


func index_of(m: Node, id: String) -> int:
	return m.toolbar.type_ids().find(id)


func floats() -> Array:
	return main.get_tree().get_nodes_in_group("float_text")


func _test_arrival_status() -> void:
	# No room: the usual blocker for a new player (Keep only: 2 people, 2 beds).
	var e := fresh(2, 0)
	var st: Dictionary = e.jobs.arrival_status(e)
	check(not bool(st.ok) and str(st.reason) == "Build a House for a new villager",
		"no room: 'Build a House for a new villager' (%s)" % str(st.reason))
	check(not e.jobs.can_arrive(e), "can_arrive agrees with arrival_status (no room)")
	# Houses first, even when everything else is wrong too.
	e.jobs.welcome = false
	check(str(e.jobs.arrival_status(e).reason) == "Build a House for a new villager",
		"no room is said before the welcome gate")

	# Food: room and everything else fine, Food at 0.
	e = fresh(2, 40)
	e.resources.stock["food"] = 0.0
	e.jobs.tick(e, 0.5)   # re-checks the Food surplus
	st = e.jobs.arrival_status(e)
	check(not bool(st.ok) and str(st.reason) == "New villagers need more Food",
		"food: 'New villagers need more Food' (%s)" % str(st.reason))

	# The town is full: the impressiveness cap (impress.gd sets jobs.cap).
	e = fresh(2, 40)
	e.jobs.tick(e, 0.5)
	e.jobs.cap = 2
	st = e.jobs.arrival_status(e)
	check(not bool(st.ok) and str(st.reason) == "The town is full: grow the map",
		"town cap: 'The town is full: grow the map' (%s)" % str(st.reason))

	# Not welcome: impressiveness is below the welcome value.
	e = fresh(2, 40)
	e.jobs.tick(e, 0.5)
	e.jobs.welcome = false
	st = e.jobs.arrival_status(e)
	check(not bool(st.ok) and str(st.reason) == "Make the village more impressive for newcomers",
		"welcome: 'Make the village more impressive for newcomers' (%s)" % str(st.reason))

	# OK: the seconds are the time left of this arrival at the current speed.
	e = fresh(2, 40)
	e.jobs.tick(e, 0.5)
	e.jobs.arrive = 0.5
	e.jobs.speed = 2.0
	e.jobs.arrive_seconds = 20.0
	st = e.jobs.arrival_status(e)
	check(bool(st.ok) and str(st.reason) == "", "ok: no reason")
	check(near(float(st.seconds), 5.0), "ok: half of 20 s at speed 2 = 5 s (%s)" % str(st.seconds))
	check(e.jobs.can_arrive(e), "can_arrive agrees with arrival_status (ok)")
	e.jobs.arrive = 0.0
	check(near(float(e.jobs.arrival_status(e).seconds), 10.0), "a fresh arrival takes 10 s at speed 2")


func _test_panel_line() -> void:
	var panel = main.village.people_panel
	var j: Jobs = main.economy.jobs
	panel.open()
	await frames(2)
	main.village.tutorial.check()
	check(not main.village.tutorial.banner.visible, "the hint banner waits while the People panel covers its place")
	# No Keep yet: no beds at all, so the panel says what to build.
	check(panel.arrival.text == "Build a House for a new villager",
		"panel line before the Keep: %s" % panel.arrival.text)
	var font: Font = panel.arrival.get_theme_font("font")
	var fs: int = panel.arrival.get_theme_font_size("font_size")
	var w: float = font.get_string_size(panel.arrival.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	check(w <= panel.arrival.size.x + 0.5, "the reason fits the panel (%.0f px in %.0f)" % [w, panel.arrival.size.x])
	var win := Rect2(Vector2.ZERO, Vector2(256, 256))
	check(win.encloses(panel.arrival.get_global_rect()), "the line is inside the window")
	# A House gives room and a Farm feeds the next mouth: then the line is the
	# countdown to the next villager.
	check(main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 38)) == "", "Keep placed")
	check(main.economy.try_place(main.catalog.get_type("house"), Vector2i(19, 37)) == "", "House placed")
	check(main.economy.try_place(main.catalog.get_type("farm"), Vector2i(26, 35)) == "", "Farm placed")
	await frames(2)
	rich(main)
	j.set_count("farmer", 1)   # (the Farm makes Food)
	j.tick(main.economy, 0.5)  # re-checks the Food surplus
	j.welcome = true
	j.speed = 2.0
	j.arrive_seconds = 20.0
	j.arrive = 0.5
	panel.refresh()
	check(panel.arrival.text == "Next villager in 5 s", "panel line counts down: %s" % panel.arrival.text)
	w = font.get_string_size(panel.arrival.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	check(w <= panel.arrival.size.x + 0.5, "the countdown fits the panel (%.0f px)" % w)
	j.arrive = 0.9
	panel.refresh()
	check(panel.arrival.text == "Next villager in 1 s", "it updates live: %s" % panel.arrival.text)
	# The Houses are full: the panel says why again.
	j.arrive = 0.0
	j.pool = main.economy.population_capacity()
	panel.refresh()
	check(panel.arrival.text == "Build a House for a new villager",
		"full Houses: the panel says to build a House (%s)" % panel.arrival.text)
	j.pool = 2
	panel.close()
	main.village.tutorial.check()
	check(main.village.tutorial.banner.visible, "the hint banner is back once the panel closes")


func _test_type_info() -> void:
	var e: Economy = main.economy
	var house: Dictionary = main.catalog.get_type("house")
	check(Array(e.type_details(house)).has("+0.8 Impressiveness"), "House info: '+0.8 Impressiveness'")
	check(Array(e.type_details(main.catalog.get_type("monument"))).has("+25 Impressiveness"), "Monument info: '+25'")
	check(Array(e.type_details(main.catalog.get_type("road"))).has("+0.05 Impressiveness"), "Road info: '+0.05'")
	# A type with no impressiveness says nothing about it.
	var plain := {"id": "test", "name": "Test", "size": Vector2i(1, 1), "cost": {}}
	var lines := Array(e.type_details(plain))
	var says := false
	for l in lines:
		if str(l).contains("Impressiveness"):
			says = true
	check(not says, "a type without impressiveness has no line: %s" % str(lines))
	check(e.type_summary(house).contains("Imp +0.8"), "the status line summary says 'Imp +0.8': %s" % e.type_summary(house))
	# The toolbar's hover info box for the House shows it too, and it fits.
	main.toolbar._on_hover(index_of(main, "house"))
	var tl: Array = main.toolbar.info_lines().map(func(l): return l.text)
	check(tl.has("+0.8 Impressiveness"), "House hover box: '+0.8 Impressiveness' (%s)" % str(tl))
	var widest := 0.0
	for l in main.toolbar.info_lines():
		widest = maxf(widest, l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			l.get_theme_font_size("font_size")).x + 8.0)
	check(widest <= 256.0, "the House info box still fits the 256 px window (%.0f px)" % widest)
	main.toolbar.hide_info()
	# A placed building: clicking it says its impressiveness (the status line).
	var hid: int = main.model.building_at(Vector2i(19, 37))
	check(hid != GridModel.NO_BUILDING, "the House is on the map")
	var status: String = e.building_status(hid)
	check(status.contains("Imp +0.8"), "a clicked House says 'Imp +0.8': %s" % status)
	main._on_building_clicked(hid)
	check(main.toolbar._status.text.contains("Imp +0.8"), "the status line shows it: %s" % main.toolbar._status.text)


func _test_float_text() -> void:
	# The Keep (+3) and the House (+0.8) went up in the panel test: both floated.
	var seen: Array = floats().map(func(n): return n.text)
	check(seen.has("+0.8 Imp") and seen.has("+3 Imp"), "the Keep and the House floated their points: %s" % str(seen))
	await create_timer(1.4).timeout
	check(floats().is_empty(), "the float texts freed themselves")
	main.territory.bonus = 99.0   # (the ring: room to place)
	check(main.economy.try_place(main.catalog.get_type("quarry"), Vector2i(18, 41)) == "", "Quarry placed")
	var nodes := floats()
	check(nodes.size() == 1, "placing a Quarry shows one float text")
	if nodes.size() == 1:
		check(str(nodes[0].text) == "+0.8 Imp", "it says '+0.8 Imp' (%s)" % str(nodes[0].text))
		check(nodes[0].get_parent() == main.view, "it lives in the map view (world pixels)")
		check(nodes[0].position.y <= 41 * 16, "above the Quarry's top edge (y %.0f)" % nodes[0].position.y)
	await create_timer(1.4).timeout
	check(floats().is_empty(), "the Quarry's float text freed itself too")


func _test_hint() -> void:
	var tut = main.village.tutorial
	var found := {}
	for h in tut.hints:
		if str(h.id) == "villagers":
			found = h
	check(not found.is_empty(), "a 'villagers' hint exists")
	check(str(found.get("text", "")) == "Houses bring new villagers", "its text: %s" % str(found.get("text", "")))
	check(tut.word_count(str(found.text)) <= tut.MAX_WORDS, "10 words or fewer")
	var j: Jobs = main.economy.jobs
	j.pool = 2
	check(not tut.cond("villager_room_short"), "no room hint while the Houses have space")
	j.pool = main.economy.population_capacity()
	check(tut.cond("villager_room_short"), "full Houses: the hint's condition holds")
	j.pool = 2
