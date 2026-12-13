extends "res://tests/test_base.gd"
## Builders (construction stage C2): the job, the always-one-builder rule, the
## trips and the paid-as-delivered stock. Same set-up as test_construction but
## with Village mode ON (the builder is a villager). Run:
##   godot --headless --path . -s res://tests/test_builders.gd

const ConstructionScript := preload("res://scripts/construction.gd")
const Village := preload("res://scripts/village.gd")
const CatalogScript := preload("res://scripts/building_catalog.gd")

const PATH := "user://test_builders.cfg"
const FILE := "user://test_builders_save.json"
const KEEP_AT := Vector2i(22, 38)

## The main the helpers work on.
var m: Node
var cat: BuildingCatalog


func _initialize() -> void:
	SettingsStore.default_path = PATH
	_cleanup()
	Village.forced = 1
	ConstructionScript.forced = 1
	cat = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	m = await new_main()
	_prep(m)
	_test_job()
	await _test_always_one()
	_test_refuse_remove()
	_test_back_to_idle()
	await _test_trip()
	await _test_stock_out()
	await _test_two_sites()
	await _test_losing_a_site()
	await _test_save_mid_trip()
	await _test_v15_site()
	await _test_no_builder()
	await _test_crew_at_once()
	await _test_crew_not_idle()
	await _test_crew_split()
	await _test_crew_count()
	await _test_crew_no_double_pay()
	await _test_crew_market_faster()
	await _test_crew_save()
	await _test_pace()
	await _test_off_by_default()
	m.queue_free()
	await frames(2)
	ConstructionScript.forced = -1
	Village.forced = -1
	finish("builder tests")


func _cleanup() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	for slot in [SaveGame.MANUAL, SaveGame.AUTO]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.path_for(slot)))


## Money to burn, room for everyone, and this suite moves every clock by hand.
func _prep(city: Node) -> void:
	city.set_process(false)
	city.army.animate = false
	city.caves.set_process(false)
	city.raids.set_process(false)
	city.research.set_process(false)
	city.dungeons.set_process(false)
	city.territory.bonus = 60.0
	# No storage cap: every refund lands exactly (the cap would clamp a large
	# stock and hide what the builder gave back).
	city.economy.base_storage = -1.0
	for r in city.economy.resources.ids:
		city.economy.resources.caps.erase(r)
		city.economy.resources.stock[r] = 5000.0
	city.economy.base_population = 200


## Advance the town by `seconds` of GAME time in 1/60 s steps.
func run(seconds: float, dt := 1.0 / 60.0) -> void:
	var t := 0.0
	while t < seconds - 0.000001:
		var d := minf(dt, seconds - t)
		m.town.tick(d)
		t += d


## Advance the town until `cond` holds (true) or `limit` game seconds pass.
func run_until(cond: Callable, limit := 120.0) -> bool:
	var t := 0.0
	while t < limit - 0.000001:
		m.town.tick(1.0 / 60.0)
		t += 1.0 / 60.0
		if bool(cond.call()):
			return true
	return false


## A fresh Main with its Keep down (so the villager pool exists) and the pool at
## 0 (each part sets it). Returns the Main it replaces.
func new_town() -> Node:
	var city: Node = await new_main()
	_prep(city)
	var old := m
	m = city
	check(place("keep", KEEP_AT) == "", "Keep placed (on a fresh town)")
	jobs().pool = 0
	return old


## Drops the Main it replaced, once this part is done with it.
func drop(old: Node) -> void:
	if old != null and old != m:
		old.queue_free()
	await frames(2)


func jobs() -> Jobs:
	return m.economy.jobs


func construction():
	return m.town.construction


## A free spot of `size` near `near` (no building, no terrain).
func spot(size: Vector2i, near := KEEP_AT) -> Vector2i:
	for ring in 24:
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring:
					continue
				var at := near + Vector2i(dx, dy)
				if m.model.can_place(at, size):
					return at
	return Vector2i(-1, -1)


func place(type_id: String, at: Vector2i) -> String:
	var why: String = m.economy.try_place(m.catalog.get_type(type_id), at)
	if why != "":
		print("  place %s at %s: %s" % [type_id, at, why])
	return why


## A finished building of `type_id` at `at` (setup only: straight onto the grid,
## the way apply_save does), its id.
func build(type_id: String, at: Vector2i) -> int:
	var t: Dictionary = m.catalog.get_type(type_id)
	return m.model.place(type_id, at, t.size)


func is_site(cell: Vector2i) -> bool:
	var id: int = m.model.building_at(cell)
	return id != 0 and str(m.model.get_building(id).type) == "site"


## A fresh Main with `state` applied at once, with no frame running in between,
## so the clocks (and a site's progress) stay exactly where the save left them.
func load_quiet(state: Dictionary) -> Node:
	var fresh: Node = await new_main()
	_prep(fresh)
	fresh.apply_save(state)
	return fresh


## Places a House site the builder can really work: at least `gap` tiles from
## depot `depot`, with a walkable way from it to the site (a site can seal the
## only way in). Other candidates are tried when one cannot be reached; -1 when
## none can. Returns the origin.
func place_far_site(depot: int, gap := 3) -> Vector2i:
	var size: Vector2i = m.catalog.get_type("house").size
	var depot_at: Vector2i = m.model.get_building(depot).origin
	for ring in 30:
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring:
					continue
				var cand := KEEP_AT + Vector2i(dx, dy)
				if not m.model.can_place(cand, size):
					continue
				if maxi(absi(cand.x - depot_at.x), absi(cand.y - depot_at.y)) < gap:
					continue
				if place("house", cand) != "":
					continue
				var id: int = m.model.building_at(cand)
				var one: Array[int] = [depot]
				if not m.view.carriers.route_for(id, one).is_empty():
					return cand
				m.economy.try_remove(cand)   # no way in: try another spot
	return Vector2i(-1, -1)


## The builder in the world (builders.gd).
func builder() -> Node2D:
	return m.view.builders


# --- Part 1: the job (design 1) ----------------------------------------------

func _test_job() -> void:
	print("the builder job")
	var j := jobs()
	check(j != null, "(village mode: there is a villager pool)")
	check(j.ids().has("builder"), "data/jobs.json has the builder job: %s" % str(j.ids()))
	check(j.job_name("builder") == "Builder", "it is called Builder")
	check(j.slots("builder") == 0, "no site: 0 builder slots")
	check(place("keep", KEEP_AT) == "", "Keep placed")
	j.pool = 2
	check(j.idle() == 2, "2 idle villagers")
	var at := spot(Vector2i(2, 2))
	check(place("house", at) == "" and is_site(at), "a House site goes down")
	check(construction().builder_slots() == 1, "a waiting site offers 1 builder slot")
	check(j.slots("builder") == 1, "jobs.slots(\"builder\") follows it")
	check(j.count("builder") == 1, "one villager became the builder at once (%d)" % j.count("builder"))
	check(j.idle() == 1, "the idle one went first (idle %d)" % j.idle())
	var id: int = m.model.building_at(at)
	check(construction().state_text(id) == "Builder on the way",
		"the site says: '%s'" % construction().state_text(id))
	check(m.economy.building_status(id).find("Builder on the way") >= 0,
		"the status line: %s" % m.economy.building_status(id))
	check(m.economy.try_remove(at) == "", "(clean up) the site is demolished")
	run(0.05)
	check(j.count("builder") == 0 and j.idle() == 2, "(clean up) the builder is back to idle")


# --- Part 2: which villager (design 2) ---------------------------------------

func _test_always_one() -> void:
	print("always one builder, from the biggest job, farmers last")
	var city: Node = await new_main()
	_prep(city)
	var keep_main := m
	m = city
	var j := jobs()
	check(place("keep", KEEP_AT) == "", "Keep placed on the clean map")
	# Two Farms (1 Farmer each) and two Woodcutters (1 Woodcutter each).
	for i in 2:
		build("farm", spot(Vector2i(2, 2)))
		build("woodcutter", spot(Vector2i(2, 2)))
	check(j.slots("farmer") == 2 and j.slots("woodcutter") == 2,
		"two Farms and two Woodcutters offer their slots (%d/%d)" % [j.slots("farmer"), j.slots("woodcutter")])
	j.pool = 4
	j.set_count("farmer", 2)
	j.set_count("woodcutter", 2)
	check(j.idle() == 0 and j.count("farmer") == 2 and j.count("woodcutter") == 2,
		"4 villagers at work, nobody idle (%s)" % str(j.assigned))
	var at := spot(Vector2i(2, 2))
	check(place("house", at) == "" and is_site(at), "a House site goes down")
	check(j.count("builder") == 1, "somebody became the builder")
	check(j.count("woodcutter") == 1 and j.count("farmer") == 2,
		"a tie goes to the job listed last: woodcutter %d, farmer %d" % [j.count("woodcutter"), j.count("farmer")])
	# A clear biggest job wins, even over the order.
	check(m.economy.try_remove(at) == "", "(clean up) the site is demolished")
	run(0.05)
	check(j.count("builder") == 0, "(set-up) no builder again")
	j.pool = 3
	j.set_count("woodcutter", 1)
	check(j.idle() == 0 and j.count("farmer") == 2 and j.count("woodcutter") == 1,
		"(set-up) 2 Farmers, 1 Woodcutter, nobody idle (%s)" % str(j.assigned))
	var at2 := spot(Vector2i(2, 2))
	check(place("house", at2) == "" and is_site(at2), "another House site goes down")
	check(j.count("builder") == 1 and j.count("farmer") == 1,
		"the biggest job gave one up: farmer %d, builder %d" % [j.count("farmer"), j.count("builder")])
	m.queue_free()
	await frames(2)
	m = keep_main


# --- Part 3: the minus does nothing (design 2) -------------------------------

func _test_refuse_remove() -> void:
	print("the last builder cannot be taken off")
	var j := jobs()
	var at := spot(Vector2i(2, 2))
	check(place("house", at) == "" and is_site(at), "a House site waits")
	check(j.count("builder") >= 1, "there is a builder")
	check(j.can_remove("builder") != "", "can_remove says why: '%s'" % j.can_remove("builder"))
	check(not j.remove("builder"), "the minus does nothing")
	check(j.count("builder") >= 1, "the builder is still there")
	check(m.economy.try_remove(at) == "", "(clean up) the site is demolished")


# --- Part 4: back to idle with no site (design 1) ----------------------------

func _test_back_to_idle() -> void:
	print("no site: the builder goes back to idle")
	var j := jobs()
	var idle_before: int = j.idle()
	var at := spot(Vector2i(2, 2))
	check(place("house", at) == "" and is_site(at), "a House site waits")
	check(j.count("builder") == 1, "(set-up) one builder")
	check(m.economy.try_remove(at) == "", "the site is demolished")
	check(construction().builder_slots() == 0, "no site: 0 slots")
	run(0.05)
	check(j.count("builder") == 0, "the builder is off the job")
	check(j.idle() == idle_before + 1, "it went back to idle (idle %d, was %d)" % [j.idle(), idle_before])


# --- Part 5: a trip (design 3-4) ---------------------------------------------

func _test_trip() -> void:
	print("a trip: the stock drops at the depot, the site gets it on arrival")
	var old := await new_town()
	var c = construction()
	var j := jobs()
	var st_at := spot(Vector2i(2, 2))
	var st_id := build("storehouse", st_at)
	check(st_id != 0, "a Storehouse stands")
	var at := place_far_site(st_id, 4)
	check(at != Vector2i(-1, -1), "a House site 4+ tiles off, with a way to it")
	check(is_site(at), "(a site)")
	var wood0: float = m.economy.resources.get_amount("wood")
	j.pool = 2
	run(0.05)
	var b := builder()
	check(b.site != 0 and j.count("builder") == 1, "it has its builder")
	var id: int = m.model.building_at(at)
	var early := false
	var saw := false
	var drop := -1.0
	var prev: String = str(b.state)
	var t := 0.0
	while t < 60.0 and drop < 0.0:
		m.town.tick(1.0 / 60.0)
		t += 1.0 / 60.0
		if b.state == "to_depot":
			saw = true
			if b.load > 0.0 or absf(m.economy.resources.get_amount("wood") - wood0) > 0.001:
				early = true
		elif prev == "to_depot" and b.state == "to_site":
			drop = wood0 - m.economy.resources.get_amount("wood")
		prev = b.state
	check(saw, "it walked out to the depot (%.1f s)" % t)
	check(not early, "nothing is taken while it walks out")
	check(absf(drop - 10.0) < 0.001, "the stock drops by the one load as it leaves (%.1f)" % drop)
	check(absf(b.load - 10.0) < 0.001 and c.delivered_of(id).is_empty(),
		"it carries the load; the site has nothing yet")
	var carried := 0.0
	while carried < 60.0 and b.state != "at_site":
		m.town.tick(1.0 / 60.0)
		carried += 1.0 / 60.0
	check(int(c.delivered_of(id).get("wood", 0)) == 10, "on arrival the site has the 10 Wood")
	check(float(c.record_of(id).done) < 0.05, "and next to no work yet (%.3f s: it just arrived)"
		% float(c.record_of(id).done))
	check(run_until(func(): return str(m.model.get_building(m.model.building_at(at)).type) == "house", 120.0),
		"it finishes the trips and the work")
	check(absf(m.economy.resources.get_amount("wood") - (wood0 - 15.0)) < 0.001,
		"in all its 15 Wood were paid (%.1f)" % (wood0 - m.economy.resources.get_amount("wood")))
	await drop(old)


# --- Part 6: stock at 0 (design 4, 6) ----------------------------------------

func _test_stock_out() -> void:
	print("stock at 0: Waiting for Wood, then the trips start again")
	var old := await new_town()
	var c = construction()
	var j := jobs()
	j.pool = 2
	var at := spot(Vector2i(2, 2))
	check(place("house", at) == "", "House site placed while the Wood is in the store")
	var id: int = m.model.building_at(at)
	m.economy.resources.stock["wood"] = 0.0
	run(8.0)
	check(c.delivered_of(id).is_empty(), "nothing arrived")
	check(absf(c.fraction(id)) < 0.001, "and nothing was built")
	check(c.state_text(id) == "Waiting for Wood", "the site says: '%s'" % c.state_text(id))
	check(m.economy.building_status(id).find("Waiting for Wood") >= 0,
		"the status line says it too: %s" % m.economy.building_status(id))
	# A tap: one line each in the phone's info box (stage C2, design 6).
	m._on_building_clicked(id)
	check(m.peek_site == id, "a tap on the site remembers it for the phone box")
	check(m.toolbar.status_text().find("Waiting for Wood") >= 0,
		"the status line: %s" % m.toolbar.status_text())
	if m.phone_deck != null:
		var box: String = str(m.phone_deck._peek_site_text())
		check(box.begins_with("House: building") and box.find("Waiting for Wood") >= 0,
			"the phone info box says the same: %s" % box.replace("\n", " / "))
	check(builder().site == id, "the builder stays at it")
	check(j.can_remove("builder") != "", "and cannot be taken off")
	m.economy.resources.stock["wood"] = 20.0
	check(run_until(func(): return float(c.record_of(id).done) > 0.5, 60.0),
		"with Wood back it fetches and builds again")
	await drop(old)


# --- Part 7: two sites (design 4) -------------------------------------------

func _test_two_sites() -> void:
	print("two sites: the older first, a site out of materials skipped")
	var old := await new_town()
	var c = construction()
	var j := jobs()
	j.pool = 2
	var a_at := spot(Vector2i(2, 2))
	check(place("house", a_at) == "" and is_site(a_at), "the older House site")
	var a_id: int = m.model.building_at(a_at)
	var b_at := spot(Vector2i(2, 2))
	check(place("house", b_at) == "" and is_site(b_at), "the younger House site")
	var b_id: int = m.model.building_at(b_at)
	check(b_id > a_id, "(set-up) the second has the higher id (%d > %d)" % [b_id, a_id])
	run(0.05)
	check(builder().site == a_id, "the builder serves the older one first")
	# The older one's material is out; the younger one is already delivered: it
	# is skipped for the next one.
	m.economy.resources.stock["wood"] = 0.0
	c.deliver(b_id, "wood", 15)
	check(run_until(func(): return int(builder().site) == b_id, 10.0),
		"a site out of materials is skipped for the next (%d)" % builder().site)
	check(run_until(func(): return str(m.model.get_building(m.model.building_at(b_at)).type) == "house", 60.0),
		"the younger one goes up")
	run(0.1)
	check(c.count() == 1 and builder().site == a_id, "then the builder goes back to wait at the older one")
	check(c.state_text(a_id) == "Waiting for Wood", "which says: '%s'" % c.state_text(a_id))
	m.economy.resources.stock["wood"] = 30.0
	check(run_until(func(): return c.count() == 0, 120.0), "with Wood back, the older one goes up too")
	await drop(old)


# --- Part 8: losing a site (design 7) ---------------------------------------

## True while the builder holds a load for site `id`.
func b_carrying(id: int) -> bool:
	return int(builder().site) == id and builder().carrying()


func _test_losing_a_site() -> void:
	print("demolish gives delivered + the load in hand; a raid only the load")
	var old := await new_town()
	var c = construction()
	var j := jobs()
	j.pool = 2
	var at := spot(Vector2i(2, 2))
	var wood0: float = m.economy.resources.get_amount("wood")
	check(place("house", at) == "", "House site placed")
	var id: int = m.model.building_at(at)
	check(run_until(func(): return b_carrying(id), 60.0), "(set-up) the builder is on its way with a load")
	check(absf(m.economy.resources.get_amount("wood") - (wood0 - 10.0)) < 0.001, "(set-up) one load paid")
	check(m.model.building_at(at) != 0, "(set-up) still a site")
	check(m.economy.try_remove(at) == "", "demolished mid-trip")
	check(absf(m.economy.resources.get_amount("wood") - wood0) < 0.001,
		"the load in its hands came back (%.1f)" % m.economy.resources.get_amount("wood"))
	# Destroyed: what was delivered is lost, only the load in hand comes back.
	var at2 := spot(Vector2i(2, 2))
	wood0 = m.economy.resources.get_amount("wood")
	check(place("house", at2) == "", "another House site placed")
	var id2: int = m.model.building_at(at2)
	check(run_until(func(): return int(c.delivered_of(id2).get("wood", 0)) >= 10, 60.0),
		"(set-up) one load delivered")
	check(run_until(func(): return b_carrying(id2), 60.0), "(set-up) and it is out for the last 5")
	var stock_now: float = m.economy.resources.get_amount("wood")
	check(absf(stock_now - (wood0 - 15.0)) < 0.001,
		"(set-up) all 15 paid by now (%.1f)" % (wood0 - stock_now))
	check(m.building_hp.damage(id2, 999), "a big raider's hit destroys the site")
	check(m.model.building_at(at2) == 0, "the site is gone")
	check(absf(m.economy.resources.get_amount("wood") - (stock_now + 5.0)) < 0.001,
		"the 10 it was delivered are lost; the 5 in hand came back (%.1f)"
		% m.economy.resources.get_amount("wood"))
	await drop(old)


# --- Part 9: a save mid-trip (design 9) -------------------------------------

func _test_save_mid_trip() -> void:
	print("a save mid-trip loses and doubles nothing")
	var old := await new_town()
	var j := jobs()
	j.pool = 2
	var st_at := spot(Vector2i(2, 2))
	var st_id := build("storehouse", st_at)
	var at := place_far_site(st_id, 4)
	check(at != Vector2i(-1, -1), "a House site 4+ tiles off, with a way to it")
	var wood0: float = m.economy.resources.get_amount("wood")
	check(run_until(func(): return builder().carrying(), 60.0), "(set-up) it is carrying a load")
	var state: Dictionary = m.collect_state()
	check(state.has("builder") and int(state.builder.get("load", 0)) == 10,
		"the save has the load in its hands (%s)" % str(state.builder))
	check(absf(wood0 - m.economy.resources.get_amount("wood") - 10.0) < 0.001,
		"(set-up) the stock paid for that load once")
	var fresh := await load_quiet(state)
	check(fresh.view.builders.carrying() and absf(float(fresh.view.builders.load) - 10.0) < 0.001,
		"after the load it still carries the 10")
	check(absf(fresh.economy.resources.get_amount("wood") - (wood0 - 10.0)) < 0.001,
		"and the stock was not charged again (%s)" % fresh.economy.resources.get_amount("wood"))
	var t := 0.0
	var done := false
	while t < 120.0 and not done:
		fresh.town.tick(1.0 / 60.0)
		t += 1.0 / 60.0
		var bid: int = fresh.model.building_at(at)
		done = bid != 0 and str(fresh.model.get_building(bid).type) == "house"
	check(done, "it finishes after the load (%.1f s)" % t)
	check(absf(fresh.economy.resources.get_amount("wood") - (wood0 - 15.0)) < 0.001,
		"in all the site cost its 15 Wood, nothing lost or doubled (%.1f paid)"
		% (wood0 - fresh.economy.resources.get_amount("wood")))
	fresh.queue_free()
	await frames(2)
	await drop(old)


# --- Part 10: a version 15 site was paid in full (design 9) -----------------

func _test_v15_site() -> void:
	print("a version 15 site loads fully delivered")
	var old := await new_town()
	var c = construction()
	var j := jobs()
	j.pool = 2
	var at := spot(Vector2i(2, 2))
	var old_entry := {"target": "house", "origin": at, "size": Vector2i(2, 2),
		"done": 4.0, "need": 11.5, "paid": {"wood": 15}}
	c.load_state([old_entry])
	var id: int = m.model.building_at(at)
	check(id != 0 and str(m.model.get_building(id).type) == "site", "the version 15 site is back")
	check(c.delivered_of(id) == {"wood": 15} and c.cost_of_site(id) == {"wood": 15},
		"it loads fully delivered (%s of %s)" % [str(c.delivered_of(id)), str(c.cost_of_site(id))])
	check(absf(c.fraction(id) - 4.0 / 11.5) < 0.001, "with its 4 s of work (%.3f)" % c.fraction(id))
	check(c.missing(id).is_empty(), "nothing is missing")
	run(0.1)
	check(run_until(func(): return c.count() == 0, 60.0),
		"so it only has to be worked to the end (no trips)")
	# And such an entry still passes the save checker (a real read converts it
	# back: JSON.to_native, as SaveGame.read does).
	var state: Dictionary = m.collect_state()
	state["construction"] = [JSON.to_native(JSON.from_native(old_entry))]
	check(SaveGame.check_state(state) == "", "a version 15 site entry is a valid save: %s"
		% SaveGame.check_state(state))
	await drop(old)


# --- Part 11: nobody can be the builder (design 2, 6) -----------------------

func _test_no_builder() -> void:
	print("pool at 0: Needs a builder")
	var old := await new_town()
	var c = construction()
	var j := jobs()
	j.pool = 0
	var at := spot(Vector2i(2, 2))
	check(place("house", at) == "", "House site placed with nobody in the town")
	var id: int = m.model.building_at(at)
	check(j.count("builder") == 0, "nobody is the builder")
	check(c.state_text(id) == "Needs a builder", "the site says: '%s'" % c.state_text(id))
	run(5.0)
	check(absf(c.fraction(id)) < 0.001, "and makes no progress")
	j.pool = 1
	run(0.05)
	check(j.count("builder") == 1, "a villager arriving becomes the builder")
	check(c.state_text(id) != "Needs a builder", "the site stops saying it (%s)" % c.state_text(id))
	check(run_until(func(): return float(c.record_of(id).done) > 0.5, 60.0), "and the work starts")
	await drop(old)


# --- ALIVE stage 2: the builder count the player sets --------------------------

## The members of the crew working a trip right now (not idle).
func busy_members() -> int:
	var n := 0
	for b in builder().crew:
		if str(b.state) != "idle":
			n += 1
	return n


func _test_crew_at_once() -> void:
	print("ALIVE 2: 3 idle villagers and a count of 3 = three builders at once")
	var old := await new_town()
	var c = construction()
	var j := jobs()
	check(c.wanted == 1, "the count starts at 1 (data/construction.json builders: %d)" % c.wanted)
	check(c.builders_max() >= 3, "it may go up to builders_max (%d)" % c.builders_max())
	j.pool = 3
	build("storehouse", spot(Vector2i(2, 2)))
	m.town.set_builders_wanted(3)
	check(c.wanted == 3, "the player set the count to 3 (%d)" % c.wanted)
	check(j.count("builder") == 0, "no site yet: nobody is a builder")
	var at := spot(Vector2i(2, 2))
	check(place("market", at) == "" and is_site(at), "a Market site goes down")
	check(j.slots("builder") == 3, "a waiting site offers 3 builder slots (%d)" % j.slots("builder"))
	check(j.count("builder") == 3 and j.idle() == 0, "all three idle villagers became builders at once (%d, idle %d)" % [j.count("builder"), j.idle()])
	run(0.05)
	check(builder().crew.size() == 3, "three builders walk out (%d)" % builder().crew.size())
	check(busy_members() == 3, "all three are on a trip at once (%d)" % busy_members())
	var id: int = m.model.building_at(at)
	check(run_until(func(): return builder().workers_at(id) >= 2, 120.0), "two or more work the one site together")
	check(run_until(func(): return c.count() == 0, 300.0), "the Market goes up")
	run(0.05)
	check(j.count("builder") == 0 and j.idle() == 3, "then all three go back to idle (%d)" % j.idle())
	await drop(old)


func _test_crew_not_idle() -> void:
	print("ALIVE 2: with nobody idle only the first builder is taken from a job")
	var old := await new_town()
	var c = construction()
	var j := jobs()
	for i in 2:
		build("farm", spot(Vector2i(2, 2)))
		build("woodcutter", spot(Vector2i(2, 2)))
	j.pool = 4
	j.set_count("farmer", 2)
	j.set_count("woodcutter", 2)
	m.town.set_builders_wanted(3)
	var at := spot(Vector2i(2, 2))
	check(place("house", at) == "" and is_site(at), "a House site goes down")
	check(j.count("builder") == 1, "only ONE builder (taken from the biggest job): %d" % j.count("builder"))
	check(j.count("farmer") + j.count("woodcutter") == 3, "the other jobs keep their people (%s)" % str(j.assigned))
	j.pool = 5   # a newcomer arrives: idle
	run(0.05)
	check(j.count("builder") == 2 and j.idle() == 0, "an idle newcomer becomes a builder at once (%d, idle %d)" % [j.count("builder"), j.idle()])
	await drop(old)


func _test_crew_split() -> void:
	print("ALIVE 2: two builders split two sites")
	var old := await new_town()
	var j := jobs()
	j.pool = 2
	build("storehouse", spot(Vector2i(2, 2)))
	m.town.set_builders_wanted(2)
	var a_at := spot(Vector2i(2, 2))
	check(place("house", a_at) == "" and is_site(a_at), "a House site")
	var b_at := spot(Vector2i(2, 2))
	check(place("house", b_at) == "" and is_site(b_at), "a second House site")
	var a_id: int = m.model.building_at(a_at)
	var b_id: int = m.model.building_at(b_at)
	run(0.05)
	var sites := []
	for b in builder().crew:
		sites.append(int(b.site))
	sites.sort()
	var want := [a_id, b_id]
	want.sort()
	check(sites == want, "one builder on each site (%s, want %s)" % [str(sites), str(want)])
	check(run_until(func(): return construction().count() == 0, 200.0), "both go up")
	await drop(old)


func _test_crew_count() -> void:
	print("ALIVE 2: the count goes 0..builders_max, and 0 means no builder")
	var old := await new_town()
	var c = construction()
	var j := jobs()
	j.pool = 2
	check(m.town.set_builders_wanted(99) == c.builders_max(), "clamped to builders_max (%d)" % c.wanted)
	check(m.town.set_builders_wanted(-4) == 0, "and to 0 (%d)" % c.wanted)
	var at := spot(Vector2i(2, 2))
	check(place("house", at) == "" and is_site(at), "a House site goes down")
	var id: int = m.model.building_at(at)
	check(j.count("builder") == 0, "count 0: nobody becomes a builder")
	check(c.state_text(id) == "Needs a builder", "the site says: '%s'" % c.state_text(id))
	run(3.0)
	check(absf(c.fraction(id)) < 0.001, "and it makes no progress")
	m.town.set_builders_wanted(1)
	check(j.count("builder") == 1, "back to 1: a builder at once (%d)" % j.count("builder"))
	m.town.set_builders_wanted(2)
	check(j.count("builder") == 2, "2: another idle villager at once (%d)" % j.count("builder"))
	m.town.set_builders_wanted(1)
	run(0.05)
	check(j.count("builder") == 1 and j.idle() == 1, "down to 1: one goes back to idle (%d, idle %d)" % [j.count("builder"), j.idle()])
	check(builder().crew.size() == 1, "and leaves the crew (%d)" % builder().crew.size())
	await drop(old)


func _test_crew_no_double_pay() -> void:
	print("ALIVE 2: three builders on one House pay its 15 Wood once")
	var old := await new_town()
	var j := jobs()
	j.pool = 3
	build("storehouse", spot(Vector2i(2, 2)))
	m.town.set_builders_wanted(3)
	var wood0: float = m.economy.resources.get_amount("wood")
	var at := spot(Vector2i(2, 2))
	check(place("house", at) == "" and is_site(at), "a House site goes down")
	check(run_until(func(): return construction().count() == 0, 200.0), "it goes up")
	run(0.5)
	check(absf(wood0 - m.economy.resources.get_amount("wood") - 15.0) < 0.001,
		"exactly 15 Wood left the stock (%.1f)" % (wood0 - m.economy.resources.get_amount("wood")))
	await drop(old)


## Game seconds a crew of `n` takes for a Market a few tiles from the Storehouse.
func market_time(n: int) -> float:
	var old := await new_town()
	var j := jobs()
	j.pool = n
	var st := build("storehouse", spot(Vector2i(2, 2)))
	m.town.set_builders_wanted(n)
	var at := Vector2i(-1, -1)
	var size: Vector2i = m.catalog.get_type("market").size
	var depot_at: Vector2i = m.model.get_building(st).origin
	for ring in range(4, 12):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				var cand := depot_at + Vector2i(dx, dy)
				if at.x >= 0 or maxi(absi(dx), absi(dy)) != ring or not m.model.can_place(cand, size):
					continue
				if place("market", cand) == "":
					var one: Array[int] = [st]
					if not m.view.carriers.route_for(m.model.building_at(cand), one).is_empty():
						at = cand
					else:
						m.economy.try_remove(cand)
	var t := 0.0
	while t < 600.0 and construction().count() > 0:
		m.town.tick(1.0 / 60.0)
		t += 1.0 / 60.0
	await drop(old)
	return t if at.x >= 0 else -1.0


func _test_crew_market_faster() -> void:
	print("ALIVE 2: a Market goes up faster with three builders than with one")
	var one := await market_time(1)
	var three := await market_time(3)
	check(one > 0.0 and three > 0.0, "both Markets went up (%.1f s, %.1f s)" % [one, three])
	check(three < one * 0.75, "three builders: %.1f s, one: %.1f s" % [three, one])


func _test_crew_save() -> void:
	print("ALIVE 2: the count and every load in the crew's hands are saved")
	var old := await new_town()
	var j := jobs()
	j.pool = 3
	var st := build("storehouse", spot(Vector2i(2, 2)))
	m.town.set_builders_wanted(3)
	var at := place_far_site(st, 5)
	check(at != Vector2i(-1, -1), "a House site 5+ tiles off, with a way to it")
	var at2 := place_far_site(st, 5)
	check(at2 != Vector2i(-1, -1), "a second House site")
	var wood0: float = m.economy.resources.get_amount("wood")
	check(run_until(func():
		var n := 0
		for b in builder().crew:
			if b.carrying():
				n += 1
		return n >= 2, 60.0), "(set-up) two builders are carrying a load")
	var paid: float = wood0 - m.economy.resources.get_amount("wood")
	var held := 0.0
	for b in builder().crew:
		held += float(b.load) if b.carrying() else 0.0
	var state: Dictionary = m.collect_state()
	check(int(state.get("builders_wanted", -1)) == 3, "the save says the count: %s" % str(state.get("builders_wanted")))
	check(state.has("builder") and state.get("builder_crew") is Array, "the lead's load under builder, the others under builder_crew")
	var fresh := await load_quiet(state)
	check(fresh.town.construction.wanted == 3, "loaded: the count is 3 (%d)" % fresh.town.construction.wanted)
	var held2 := 0.0
	for b in fresh.view.builders.crew:
		held2 += float(b.load) if b.carrying() else 0.0
	check(absf(held2 - held) < 0.001, "the loads in their hands came back (%.1f of %.1f)" % [held2, held])
	check(absf((wood0 - fresh.economy.resources.get_amount("wood")) - paid) < 0.001,
		"and the stock was not charged again")
	var t := 0.0
	while t < 200.0 and fresh.town.construction.count() > 0:
		fresh.town.tick(1.0 / 60.0)
		t += 1.0 / 60.0
	check(fresh.town.construction.count() == 0, "both go up after the load (%.1f s)" % t)
	check(absf((wood0 - fresh.economy.resources.get_amount("wood")) - 30.0) < 0.001,
		"in all 30 Wood for two Houses, nothing lost or doubled (%.1f)" % (wood0 - fresh.economy.resources.get_amount("wood")))
	fresh.queue_free()
	await frames(2)


# --- Part 12: forced -1 in a -s script (design 11) --------------------------

func _test_off_by_default() -> void:
	print("forced -1 in a -s script: as before C1")
	ConstructionScript.forced = -1
	Village.forced = -1
	check(not ConstructionScript.on(), "construction is off in a -s script")
	check(not Village.on(), "(village mode too)")
	var city: Node = await new_main()
	_prep(city)
	var old := m
	m = city
	check(city.town.construction == null and city.view.builders == null, "no construction and no builder")
	check(place("keep", KEEP_AT) == "", "Keep placed")
	var at := spot(Vector2i(2, 2))
	var wood0: float = m.economy.resources.get_amount("wood")
	check(place("house", at) == "", "a House is placed")
	check(str(m.model.get_building(m.model.building_at(at)).type) == "house", "and stands at once")
	check(absf(m.economy.resources.get_amount("wood") - (wood0 - 15.0)) < 0.001, "paid at once, as always")
	city.queue_free()
	await frames(2)
	m = old
	ConstructionScript.forced = 1
	Village.forced = 1

# --- Part 13: the pace (how long one builder takes) -------------------------

## What one builder takes (game seconds) from placing a site to the building
## standing, in THIS rig: a fresh town, a Storehouse on the first free 2x2 spot
## by the Keep, the type's site 6 tiles off it with a walkable way, one builder,
## plenty of stock. Measured 2026-12-13; the numbers are deterministic (a manual
## tick clock, no frames), and tests/probe_build_times.gd printed the same shape
## on its own rig (33.7 / 91.8 / 297.0 s) -- it places the Storehouse at another
## spot and the site nearer the Keep, so a shorter first walk, 17 s less on a
## House. Nothing else reads either set, so a builder's pace could drift (a
## slower walk, a smaller load, a second trip per site) and no check would say
## so. That is what this part is for: a deliberate pacing change updates the
## table, an accident fails here.
const PACE := {"house": 50.6, "market": 130.1, "monument": 452.5}
## Every build above may move by this share before the pace has really changed.
const PACE_TOLERANCE := 0.15
## builders.gd WALK_SPEED (px per second on grass): the walking half of the pace.
const PACE_WALK_SPEED := 18.0


func _test_pace() -> void:
	print("the pace: one builder's build times stay where they were measured")
	check(absf(float(builder().WALK_SPEED) - PACE_WALK_SPEED) < 0.001,
		"the builder still walks at %.0f px/s on grass (%.1f)" % [PACE_WALK_SPEED, builder().WALK_SPEED])
	for type_id in ["house", "market", "monument"]:
		await _measure_pace(str(type_id))


## A fresh town with a Storehouse, a `type_id` site 6 tiles off and one builder;
## checks the trips it took, that it was never faster than the work it holds,
## that the walking half took as long as the ground it covered, and that the
## whole build lands near the measured time.
func _measure_pace(type_id: String) -> void:
	var old := await new_town()
	var c = construction()
	var j := jobs()
	j.pool = 1
	m.economy.impress_lock = Callable()   # the Monument asks for impressiveness: measure it anyway
	var t: Dictionary = m.catalog.get_type(type_id)
	var st_at := spot(Vector2i(2, 2))
	var st_id := build("storehouse", st_at)
	check(st_id != 0, "(set-up) a Storehouse stands for the %s" % type_id)
	if st_id == 0:
		await drop(old)
		return
	var site_at := Vector2i(-1, -1)
	var dist := 0
	for want in [6, 5, 7, 4, 3]:
		for dy in range(-want, want + 1):
			for dx in range(-want, want + 1):
				if maxi(absi(dx), absi(dy)) != want:
					continue
				var cand := st_at + Vector2i(dx, dy)
				if not m.model.can_place(cand, t.size):
					continue
				if place(type_id, cand) != "":
					continue
				var id: int = m.model.building_at(cand)
				var one: Array[int] = [st_id]
				if not m.view.carriers.route_for(id, one).is_empty():
					site_at = cand
					dist = want
					break
			if site_at != Vector2i(-1, -1):
				break
		if site_at != Vector2i(-1, -1):
			break
	check(site_at != Vector2i(-1, -1), "a %s site %d tiles off, with a way to it" % [type_id, dist])
	if site_at == Vector2i(-1, -1):
		await drop(old)
		return
	var b := builder()
	var trips := 0
	var prev := ""
	var t0 := 0.0
	var done := false
	# Since ALIVE stage 2 the builder is a crew; this rig measures ONE builder (the
	# default count), the lead member. Keep a hold of it: the crew empties once no
	# site waits, and its `walked` is read after the build.
	var who = null
	var most := 0
	while t0 < 1200.0 and not done:
		m.town.tick(1.0 / 60.0)
		t0 += 1.0 / 60.0
		most = maxi(most, b.crew.size())
		if who == null and b.lead() != null:
			who = b.lead()
		if b.state != prev:
			if b.state == "to_depot":
				trips += 1
			prev = b.state
		var bid: int = m.model.building_at(site_at)
		done = bid != 0 and str(m.model.get_building(bid).type) == type_id
	check(done, "the %s goes up (%.1f s)" % [type_id, t0])
	check(most == 1 and who != null, "one builder did the whole %s (crew of %d at most)" % [type_id, most])
	if who == null:
		await drop(old)
		return
	# The trips follow from the cost and one load: 15 Wood is 2 trips of 10 + 5.
	var want_trips := 0
	var load: int = c.builder_load()
	for r in t.get("cost", {}):
		want_trips += ceili(float(t.cost[r]) / float(load))
	check(trips == want_trips, "it took the %d trips its cost needs (%d)" % [want_trips, trips])
	# Never faster than the work itself: the site cannot advance while it walks.
	var work: float = c.seconds_for(t)
	check(t0 >= work, "no faster than the %.1f s of work inside it (%.1f s)" % [work, t0])
	# The walking half is exactly the ground covered at the builder's speed: one
	# tick's remainder can be lost at each arrival, and there are 2 per trip + 1.
	var legs := trips * 2 + 1
	var walked_s: float = float(who.walked) / PACE_WALK_SPEED
	var slack := float(legs) / 60.0 + 0.1
	check(absf((t0 - work) - walked_s) <= slack,
		"the walking half is the ground it covered (%.2f s of walk for %.1f px, %.2f s)"
		% [walked_s, float(who.walked), t0 - work])
	var base: float = float(PACE[type_id])
	check(absf(t0 - base) <= base * PACE_TOLERANCE,
		"about %.1f s, as measured, within %d%% (%.1f s)"
		% [base, int(PACE_TOLERANCE * 100.0), t0])
	await drop(old)
