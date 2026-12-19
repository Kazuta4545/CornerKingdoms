extends "res://tests/test_base.gd"
## Construction (scripts/construction.gd): a placed building first stands as a
## building site and becomes the building when its builder has carried
## everything it costs to it and worked the build time (stage C2: the builder is
## a villager, so this suite runs Village mode ON). Run:
##   godot --headless --path . -s res://tests/test_construction.gd
## Covers: the numbers in data/construction.json, a House site (size, nothing
## paid at placement, no population, the loads, 11.5 s of work, the normal
## signals at the end), the instant types, every rule that must keep ignoring a
## site (caps, production, needs_adjacent, quests/achievements counts, research,
## influence), a site's HP and the raid target picker, the refund on demolish and
## none on a raider's kill, a mid-build save that loads with its progress and its
## materials, every fixture loading with no sites, x2 building twice as fast,
## pause, and `forced = 0` (today's "the building is there at once"). The
## builder's own rules are in tests/test_builders.gd.

const ConstructionScript := preload("res://scripts/construction.gd")
const Village := preload("res://scripts/village.gd")
const CatalogScript := preload("res://scripts/building_catalog.gd")
const GridModelScript := preload("res://scripts/grid_model.gd")
const EconomyScript := preload("res://scripts/economy.gd")

const PATH := "user://test_construction.cfg"
const FILE := "user://test_construction_save.json"
const FIX := "res://tests/fixtures/"
const KEEP_AT := Vector2i(22, 38)
## Every building the shop offers with the cost it is placed for: the sum of
## its amounts is what the build time is made of.
const COSTS := {"house": 15, "farm": 10, "storehouse": 10, "woodcutter": 15, "quarry": 35,
	"market": 60, "manor": 55, "watchtower": 40, "barracks": 40, "archery_range": 40,
	"research": 60, "monument": 280}

var main: Node
## The main the helpers work on (inside one test it is a second, clean map).
var m: Node
var cat: BuildingCatalog


func _initialize() -> void:
	SettingsStore.default_path = PATH
	_cleanup()
	# A suite is a `-s` script: construction is off unless it is forced on.
	check(not ConstructionScript.on(), "forced -1 in a -s script: construction off")
	cat = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	Village.forced = 1   # the builder is a villager (stage C2)
	ConstructionScript.forced = 1
	main = await new_main()
	m = main
	_prep(main)
	_test_data()
	_test_instant_and_keep()
	await _test_house()
	_test_rules()
	await _test_hp_and_raiders()
	_test_refund()
	await _test_save()
	await _test_fixtures()
	await _test_speed_and_pause()
	_test_off()
	main.queue_free()
	await frames(2)
	_cleanup()
	ConstructionScript.forced = -1
	Village.forced = -1
	finish("construction tests")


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
	for r in city.economy.resources.ids:
		city.economy.resources.caps.erase(r)   # refunds are exact
		city.economy.resources.stock[r] = 5000.0
	city.economy.base_population = 200


## Advance the town by `seconds` of GAME time in 1/60 s steps: exactly what
## main._process hands town.tick() at x1.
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


## A free 1x1 spot that touches `cell` edge to edge.
func beside(cell: Vector2i) -> Vector2i:
	for dir in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
		if m.model.can_place(cell + dir, Vector2i.ONE):
			return cell + dir
	return Vector2i(-1, -1)


## Demolish every site standing (so a test starts with no site of its own to
## serve), and let the builder notice. The materials come back as the stock.
func _clear_sites() -> void:
	var c = m.town.construction
	for id in c.sites.keys():
		m.economy.try_remove(c.record_of(int(id)).origin)
	run(0.05)


func place(type_id: String, at: Vector2i) -> String:
	var why: String = m.economy.try_place(m.catalog.get_type(type_id), at)
	if why != "":
		print("  place %s at %s: %s" % [type_id, at, why])
	return why


func type_of(cell: Vector2i) -> String:
	var id: int = m.model.building_at(cell)
	return "" if id == 0 else str(m.model.get_building(id).type)


func is_site(cell: Vector2i) -> bool:
	return type_of(cell) == "site"


## A fresh Main with `state` loaded through the real path (SaveGame.pending,
## applied at the end of _ready).
func load_fresh(state: Dictionary) -> Node:
	SaveGame.pending = {"state": state, "label": "Loaded save (test)", "scale": 1}
	var fresh: Node = await new_main()
	fresh.set_process(false)
	return fresh


## A fresh Main with `state` applied at once, with no frame running in between,
## so the clocks (and a site's progress) stay exactly where the save left them.
func load_quiet(state: Dictionary) -> Node:
	var fresh: Node = await new_main()
	_prep(fresh)
	fresh.apply_save(state)
	return fresh


# --- The numbers -------------------------------------------------------------

func _test_data() -> void:
	print("data/construction.json")
	var c = m.town.construction
	check(c != null, "the town has a construction")
	check(c.base_seconds() == 4.0 and c.per_resource() == 0.5, "base 4 s + 0.5 s per cost")
	check(int(c.cfg.get("wall_batch", 0)) == 6, "wall_batch 6 in the data (for C3)")
	check(c.builder_count() == 1 and c.builder_load() == 10, "one builder, 10 per load (stage C2)")
	check(int(c.cfg.get("builder_dust_seconds", 0)) == 1, "a build dust puff a second")
	check(str(c.cfg.get("builder_items", {}).get("wood", "")) == "log", "Wood rides as a log")
	for id in ["keep", "road", "pond", "wall", "stone_wall", "gate"]:
		check(c.is_instant(cat.get_type(id)), "%s is instant" % id)
	# Every type's build time: base 4 + 0.5 x the sum of its cost. The Monument
	# is village_only, so its numbers come from this table (the catalog skips it).
	var bad := []
	var table := []
	for id in COSTS:
		var t := {"id": id, "cost": {"wood": int(COSTS[id])}}
		var want := 4.0 + 0.5 * float(COSTS[id])
		table.append("%s %.1f" % [id, c.seconds_for(t)])
		if absf(c.seconds_for(t) - want) > 0.0001:
			bad.append("%s %.1f != %.1f" % [id, c.seconds_for(t), want])
	check(bad.is_empty(), "build time of every type: %s" % str(bad))
	print("  build times: ", ", ".join(table))
	check(c.seconds_for({"id": "house", "cost": {"wood": 15}}) == 11.5, "house 11.5 s")
	check(c.seconds_for({"id": "market", "cost": {"wood": 30, "stone": 20, "food": 10}}) == 34.0,
		"market 34 s")
	check(c.seconds_for({"id": "monument", "cost": {"wood": 120, "stone": 100, "gold": 60}}) == 144.0,
		"monument 144 s")
	check(c.seconds_for(cat.get_type("keep")) == 0.0, "the Keep takes no time")
	check(c.seconds_for({"id": "x", "cost": {}}) == 0.0, "a type with no cost takes no time")


# --- The instant types, and the Keep ----------------------------------------

func _test_instant_and_keep() -> void:
	print("instant types")
	check(place("keep", KEEP_AT) == "", "Keep placed")
	check(type_of(KEEP_AT) == "keep", "the Keep is there at once, not a site")
	main.research.done.append("stone_walls")   # unlocks the Stone Wall and the Gate
	main.research.apply_effects()
	for id in ["road", "pond", "wall", "stone_wall", "gate"]:
		var at := spot(Vector2i.ONE)
		check(place(id, at) == "" and type_of(at) == id, "%s placed at once" % id)


# --- A House site ------------------------------------------------------------

func _test_house() -> void:
	print("a House: site, loads of Wood, 11.5 s of work, then the House")
	var c = m.town.construction
	var at := spot(Vector2i(2, 2))
	var wood_before: float = m.economy.resources.get_amount("wood")
	var pop_before: int = m.economy.population_capacity()
	var placed := []
	var cb := func(id): placed.append(id)
	m.model.building_placed.connect(cb)
	check(place("house", at) == "", "House placement accepted")
	m.model.building_placed.disconnect(cb)
	var id: int = m.model.building_at(at)
	check(is_site(at), "it stands as a site")
	check(m.model.get_building(id).size == Vector2i(2, 2), "the site covers the House's 2x2")
	check(placed.size() == 1 and str(m.model.get_building(placed[0]).type) == "site",
		"the placement signal carried the site")
	check(absf(m.economy.resources.get_amount("wood") - wood_before) < 0.001,
		"placing takes nothing from the stock (paid as delivered: %.1f)" % m.economy.resources.get_amount("wood"))
	check(m.economy.population_capacity() == pop_before, "no population yet (a site is not a House)")
	check(c.count() == 1 and c.target_name(id) == "House", "the construction knows a House site")
	check(absf(float(c.record_of(id).need) - 11.5) < 0.001, "11.5 s of work to build")
	check(c.cost_of_site(id) == {"wood": 15} and c.delivered_of(id).is_empty(),
		"15 Wood to come, nothing delivered yet (%s)" % str(c.missing(id)))
	check(m.economy.jobs.count("builder") == 1, "one villager is the builder")
	check(m.economy.building_status(id).begins_with("House: building 0%"),
		"the info line: %s" % m.economy.building_status(id))
	check(m.building_hp.has_hp(id) and m.building_hp.max_of(id) == 10, "a House site has 10 HP (40 x 0.25)")
	# Walk it through the whole build, watching the rule: progress never passes
	# what was delivered, and nothing moves while the builder is away.
	var done := []
	var cb2 := func(nid): done.append([nid, str(m.model.get_building(nid).type)])
	m.model.building_placed.connect(cb2)
	var t := 0.0
	var ok_fraction := true
	var ok_progress := true
	var last := 0.0
	var longest_away := 0.0
	var away := 0.0
	while t < 90.0 and is_site(at):
		m.town.tick(1.0 / 60.0)
		t += 1.0 / 60.0
		if c.fraction(id) > c.delivered_fraction(id) + 0.0001:
			ok_fraction = false
		if c.builder_here(id):
			last = c.fraction(id)
			away = 0.0
		else:
			away += 1.0 / 60.0
			longest_away = maxf(longest_away, away)
			if c.fraction(id) > last + 0.0001:
				ok_progress = false
	m.model.building_placed.disconnect(cb2)
	check(ok_fraction, "progress never passes the delivered fraction")
	check(ok_progress, "no progress while the builder is away (longest %.1f s)" % longest_away)
	check(type_of(at) == "house", "the House stands once it is delivered and worked (%.1f s of the 90 s)" % t)
	check(done.size() == 1 and done[0][1] == "house", "with a normal building_placed signal")
	check(m.economy.population_capacity() == pop_before + 4, "the House's 4 places are there")
	check(c.count() == 0, "the construction is done with it")
	check(m.impacts.effects.any(func(e): return e.name == "builddust"), "build dust was spawned")
	check(absf(m.economy.resources.get_amount("wood") - (wood_before - 15.0)) < 0.001,
		"the two loads took 15 Wood in all")
	check(not is_site(at), "the tiles hold the House now")
	check(m.model.building_at(at) != id, "it has a new building id (a fresh building)")
	check(m.building_hp.max_of(m.model.building_at(at)) == 40, "the House itself: 40 HP")
	check(m.economy.jobs.slots("builder") == 0, "no site: no builder slot")
	run(0.05)
	check(m.economy.jobs.count("builder") == 0, "so the builder is idle again")


# --- Every rule keeps seeing only finished buildings -------------------------

func _test_rules() -> void:
	print("rules that must ignore a site")
	var e = m.economy
	var caps_before: float = e.storage_capacity()
	var at := spot(m.catalog.get_type("storehouse").size)   # 2x2 in village mode
	check(place("storehouse", at) == "" and is_site(at), "Storehouse site placed")
	check(e.storage_capacity() == caps_before, "a Storehouse site adds no storage (%d)" % int(e.storage_capacity()))
	check(m.catalog.count_built(m.model, "storehouse") == 0, "count_built: no Storehouse yet")
	check(not m.research.has_building(), "research.has_building(): no Research yet")
	var farm_at := spot(Vector2i(2, 2))
	var food_before: float = float(e.production_rates().get("food", 0.0))
	check(place("farm", farm_at) == "" and is_site(farm_at), "Farm site placed")
	check(float(e.production_rates().get("food", 0.0)) == food_before, "a Farm site produces no Food")
	check(e.jobs.filled(m.model.building_at(farm_at)) == 0, "nobody works in a Farm site")
	check(run_until(func(): return type_of(at) == "storehouse" and type_of(farm_at) == "farm", 180.0),
		"both went up (the builder served them in turn)")
	check(type_of(at) == "storehouse" and type_of(farm_at) == "farm", "both went up")
	var st_storage := float(m.catalog.get_type("storehouse").get("storage", 0))
	check(e.storage_capacity() == caps_before + st_storage,
		"the finished Storehouse adds its %d" % int(st_storage))
	check(m.catalog.count_built(m.model, "storehouse") == 1, "count_built: one Storehouse")
	# Village mode: production needs a villager in the building (the site took
	# none, the finished Farm takes its one Farmer slot).
	m.economy.jobs.set_count("farmer", 1)
	run(1.0)
	check(float(e.production_rates().get("food", 0.0)) > food_before, "the finished Farm produces")
	var wc_at := beside(at)
	check(place("woodcutter", wc_at) == "" and is_site(wc_at), "Woodcutter site beside it")
	check(run_until(func(): return type_of(wc_at) == "woodcutter", 180.0), "it went up too")
	var wc: int = m.model.building_at(wc_at)
	check(type_of(wc_at) == "woodcutter" and e.is_active(wc),
		"a finished Woodcutter next to a Storehouse is active")
	# Take the Storehouse down and put a SITE there: it must not count.
	check(e.try_remove(at) == "", "Storehouse demolished")
	check(place("storehouse", at) == "" and is_site(at), "a Storehouse site stands there now")
	var wc_info: Dictionary = m.model.get_building(wc)
	check(not e._near_type(wc_info, {"types": ["storehouse"], "tiles": 2}),
		"needs_near: a Storehouse site is not a Storehouse")
	check(not e._touches_type(wc_info, "storehouse"), "needs_adjacent: ditto")
	check(m.catalog.get_type("woodcutter").get("needs_adjacent", null) == null,
		"(village mode gives the Woodcutter no needs_adjacent rule: it wants trees)")
	# Influence: a House site grows no ring.
	var sources_before: int = m.territory.sources().size()
	var houses_before: int = m.catalog.count_built(m.model, "house")
	var h := spot(Vector2i(2, 2))
	check(place("house", h) == "" and is_site(h), "House site placed")
	check(m.territory.sources().size() == sources_before, "a House site is no influence source")
	check(m.catalog.count_built(m.model, "house") == houses_before, "quests/goals: no new House yet")
	# A unique type counts a site going up (Claude's review: two Research sites
	# could both be placed and both finish).
	var uniq: Dictionary = m.catalog.get_type("house").duplicate(true)
	uniq["unique"] = true
	var h2 := spot(Vector2i(2, 2))
	check(e.check_place(uniq, h2) == "Only one House",
		"a unique type with a site going up: '%s'" % e.check_place(uniq, h2))
	check(m.town.construction.count_target("house") == 1 and m.town.construction.count_target("farm") == 0,
		"count_target counts sites by what they will become")


# --- A site's HP, the raiders, and its death ---------------------------------

func _test_hp_and_raiders() -> void:
	print("a site's HP and the raiders")
	# A clean map: the Keep and one Market site, so the target picker has no
	# choice but the site.
	var clean: Node = await new_main()
	_prep(clean)
	var keep_main := m
	m = clean
	var c = m.town.construction
	check(place("keep", KEEP_AT) == "", "Keep placed on the clean map")
	var at := spot(Vector2i(2, 2))
	check(place("market", at) == "" and is_site(at), "Market site placed")
	var id: int = m.model.building_at(at)
	check(c.site_max_hp("house") == 10, "a House's site: 10 HP")
	check(c.site_max_hp("market") == 13, "a Market's site: 50 x 0.25 = 13")
	check(c.site_max_hp("quarry") == 13, "a Quarry's site: 13")
	check(c.site_max_hp("manor") == 18, "a Manor's site: 70 x 0.25 = 18")
	check(c.site_max_hp("keep") == 38, "a Keep's site would be 38 (150 x 0.25), if it were not instant")
	# Village mode has the Monument (120 hp): 120 x 0.25 = 30.
	check(c.site_max_hp("monument") == 30, "the Monument's site: 120 x 0.25 = 30")
	check(c.site_max_hp("storehouse") == 20, "the village Storehouse's site: 80 x 0.25 = 20")
	check(c.site_max_hp("x_no_hp") == 10 and c.cfg.get("site_hp_min", 0) == 10,
		"a type with no hp at all: the 10 minimum")
	check(m.building_hp.max_of(id) == 13 and m.building_hp.hp_of(id) == 13, "the Market site: 13/13")
	var cave: Dictionary = m.caves.caves[0]
	check(m.raids.pick_target(cave) == id, "the raiders pick the site (id %d)" % id)
	var stock: Dictionary = m.economy.resources.stock.duplicate()
	check(m.building_hp.damage(id, 99), "a big hit destroys the site")
	check(m.model.building_at(at) == 0, "gone from the grid")
	check(m.army.walkable(at) and not m.army.astar.is_point_solid(at), "its tiles are free to walk")
	check(m.economy.resources.stock == stock, "no refund")
	check(c.count() == 0 and not m.building_hp.state.has(id), "the site and its HP record are gone")
	m.queue_free()
	await frames(2)
	m = keep_main


# --- Demolish: everything back ----------------------------------------------

func _test_refund() -> void:
	print("demolishing a site gives what was delivered back")
	_clear_sites()
	# Below the 100 storage cap: a refund stops at the cap, which is not what
	# this check is about. (Food is left out of the exact sums: the villagers
	# eat it as the clock runs.)
	for r in m.economy.resources.ids:
		m.economy.resources.stock[r] = 50.0
	var at := spot(Vector2i(2, 2))
	var before: Dictionary = m.economy.resources.stock.duplicate()
	check(place("market", at) == "", "Market site placed (30W 20S 10F)")
	check(absf(m.economy.resources.get_amount("wood") - float(before.wood)) < 0.001,
		"nothing is paid at placement (30 Wood still in the store)")
	check(is_site(at), "it is a site")
	var c = m.town.construction
	var id: int = m.model.building_at(at)
	check(run_until(func(): return float(c.delivered_of(id).get("wood", 0)) >= 10.0, 60.0),
		"a load arrived")
	check(int(c.delivered_of(id).get("wood", 0)) == 10, "(set-up) 10 Wood delivered")
	check(m.economy.try_remove(at) == "", "demolished with the demolish tool")
	check(absf(m.economy.resources.get_amount("wood") - float(before.wood)) < 0.001,
		"the 10 Wood it was delivered came back (%.1f)" % m.economy.resources.get_amount("wood"))
	for r in ["stone", "gold"]:
		check(absf(m.economy.resources.get_amount(r) - float(before[r])) < 0.001,
			"%s back in full (%s)" % [r, m.economy.resources.get_amount(r)])
	check(m.model.building_at(at) == 0, "the tiles are free")
	# Once it is a building, the old half refund is back in force.
	check(place("market", at) == "", "Market site placed again")
	check(run_until(func(): return type_of(at) == "market", 240.0), "the Market stands at last")
	var before2: Dictionary = m.economy.resources.stock.duplicate()
	check(m.economy.try_remove(at) == "", "Market demolished")
	check(m.economy.resources.get_amount("wood") == float(before2.wood) + 15.0,
		"a finished building still refunds half (15 Wood)")


# --- Save and load ----------------------------------------------------------

func _test_save() -> void:
	print("a save mid-build keeps its progress and its materials")
	_clear_sites()
	var at := spot(Vector2i(2, 2))
	check(place("house", at) == "", "House site placed")
	var c = m.town.construction
	var id: int = m.model.building_at(at)
	check(run_until(func(): return float(c.record_of(id).done) >= 4.0, 60.0), "(set-up) it gets going")
	m.building_hp.damage(id, 4)   # 10 -> 6: a hurt site
	var done_now := float(c.record_of(id).done)
	var state: Dictionary = m.collect_state()
	check(state.has("construction"), "the state carries \"construction\"")
	check(int(state.construction[0].get("hp", -1)) == 6, "the site's HP is saved (%s)" % str(state.construction[0].get("hp")))
	check(state.construction.size() == 1, "one site in it")
	check(state.construction[0].target == "house" and state.construction[0].origin == at
		and state.construction[0].size == Vector2i(2, 2), "its target, origin and size")
	check(absf(float(state.construction[0].done) - done_now) < 0.001,
		"its %.2f s of work are saved" % done_now)
	check(int(state.construction[0].delivered.get("wood", 0)) == 10, "what was delivered is saved")
	check(int(state.construction[0].cost.get("wood", 0)) == 15, "and what it still costs in all")
	var sites_in_buildings := (state.buildings as Array).filter(func(b): return str(b.type) == "site")
	check(sites_in_buildings.is_empty(), "the site is not in the saved buildings list")
	check(SaveGame.VERSION == 23, "save version 23 (16 the builder's load, 17 the builder count + crew, 18 the wolf, 19 its jobs and forms, 20 its orders, 21 its levels, 22 the weather's game_time, 23 the ruins)")
	var why := SaveGame.write(FILE, state, 0.0)
	check(why == "", "written: %s" % why)
	var r: Dictionary = SaveGame.read(FILE)
	check(r.ok, "read back: %s" % r.get("error", ""))
	var fresh := await load_quiet(r.state)
	var nid: int = fresh.model.building_at(at)
	check(fresh.town.construction != null and fresh.town.construction.count() == 1, "the site is back")
	check(nid != 0 and str(fresh.model.get_building(nid).type) == "site", "as a site at the same place")
	check(str(fresh.town.construction.record_of(nid).target) == "house", "still a House")
	check(absf(float(fresh.town.construction.record_of(nid).done) - done_now) < 0.001,
		"its work is kept (%.2f)" % float(fresh.town.construction.record_of(nid).done))
	check(int(fresh.town.construction.delivered_of(nid).get("wood", 0)) == 10,
		"and the 10 Wood it was delivered (%s)" % str(fresh.town.construction.delivered_of(nid)))
	check(fresh.building_hp.max_of(nid) == 10, "with its 10 HP")
	check(fresh.building_hp.hp_of(nid) == 6, "and still hurt: %d/10" % fresh.building_hp.hp_of(nid))
	check(fresh.economy.building_status(nid).begins_with("House: building"),
		"the info line follows: %s" % fresh.economy.building_status(nid))
	var ok := false
	var t := 0.0
	while t < 90.0 - 0.000001:
		fresh.town.tick(1.0 / 60.0)
		t += 1.0 / 60.0
		if str(fresh.model.get_building(fresh.model.building_at(at)).type) == "house":
			ok = true
			break
	check(ok, "it finishes after the load (%.1f s)" % t)
	var again: Dictionary = fresh.collect_state()
	check(again.construction.size() == 0, "and is gone from the next save")
	fresh.queue_free()
	await frames(2)


func _test_fixtures() -> void:
	print("every fixture loads with no sites")
	var files := DirAccess.get_files_at(FIX)
	var n := 0
	var saved := Village.forced
	Village.forced = 1   # the real game's mode: the load path that matters
	for f in files:
		if not str(f).ends_with(".json"):
			continue
		var r: Dictionary = SaveGame.read(FIX + f)
		check(r.ok, "%s reads: %s" % [f, r.get("error", "")])
		if not r.ok:
			continue
		var fresh := await load_fresh(r.state)
		check(fresh.town.construction != null and fresh.town.construction.count() == 0,
			"%s: no sites" % f)
		var sites := 0
		for b in fresh.model.get_all_buildings().values():
			if str(b.type) == "site":
				sites += 1
		check(sites == 0, "%s: every building complete" % f)
		check(fresh.model.get_all_buildings().size() == r.state.buildings.size(),
			"%s: every saved building is back" % f)
		fresh.queue_free()
		await frames(2)
		n += 1
	Village.forced = saved
	check(n >= 5, "%d fixtures loaded" % n)


# --- x2 and pause ----------------------------------------------------------

## A bare town: a model, an economy and a construction (no Main). The builder is
## a stub: it is always at the site, so this is about advance()'s clock only.
class Stub:
	extends RefCounted
	func working_at(_id: int) -> bool: return true
	func assigned() -> bool: return true
	func stock_of(_r: String) -> float: return 99.0
	func site_finished(_id: int) -> void: pass
	func site_gone(_id: int) -> void: pass

class Rig:
	extends RefCounted
	var model: GridModel
	var economy: Economy
	var construction: RefCounted


func _rig() -> Rig:
	var r := Rig.new()
	r.model = GridModelScript.new(24, 24)
	r.economy = EconomyScript.new(r.model, cat)
	r.economy.base_storage = -1.0
	r.economy.resources.caps.clear()
	r.economy.base_population = 99
	for res in r.economy.resources.ids:
		r.economy.resources.stock[res] = 500.0
	r.construction = ConstructionScript.new()
	r.construction.setup(r.model, cat)
	r.construction.builder = Stub.new()
	r.economy.construction = r.construction
	return r


func _test_speed_and_pause() -> void:
	print("game speed and pause")
	# The engine hands _process delta x time_scale: 10 real seconds at x2 are 20
	# game seconds. Fed by hand here, exactly as Godot hands them. The stub
	# builder has already delivered the whole House (it walks at game speed
	# like everything else, which this check is not about).
	var a := _rig()
	a.economy.try_place(cat.get_type("house"), Vector2i(2, 2))
	var ida: int = a.model.building_at(Vector2i(2, 2))
	a.construction.deliver(ida, "wood", 15)
	for i in 300:
		a.construction.tick(1.0 / 60.0)   # 5 game seconds at x1
	var b := _rig()
	b.economy.try_place(cat.get_type("house"), Vector2i(2, 2))
	var idb: int = b.model.building_at(Vector2i(2, 2))
	b.construction.deliver(idb, "wood", 15)
	for i in 150:
		b.construction.tick(2.0 / 60.0)   # 2.5 real seconds at x2 = 5 game seconds
	check(idb != 0 and absf(a.construction.fraction(ida) - b.construction.fraction(idb)) < 0.001
		and absf(a.construction.fraction(ida) - 5.0 / 11.5) < 0.001,
		"x2 builds twice as fast in the same real time (%.3f vs %.3f)"
		% [a.construction.fraction(ida), b.construction.fraction(idb)])
	# Real frames: Engine.time_scale 2 really doubles the clock. A Market site
	# (34 s of work) leaves room to watch it.
	_clear_sites()
	for r in m.economy.resources.ids:
		m.economy.resources.stock[r] = 500.0
	main.set_process(true)
	Engine.time_scale = 2.0
	var at := spot(Vector2i(2, 2))
	check(place("market", at) == "", "Market site placed for the real-time run")
	var sid: int = main.model.building_at(at)
	var cm = main.town.construction
	# Wait (in game time, by hand) until the builder is at it with a load in.
	var waited := 0.0
	while waited < 60.0 and float(cm.record_of(sid).done) < 1.0:
		run(1.0)
		waited += 1.0
	var t0 := Time.get_ticks_usec()
	var before0 := float(cm.record_of(sid).done)
	await create_timer(0.5, true, false, true).timeout   # REAL seconds (not scaled)
	var real := float(Time.get_ticks_usec() - t0) / 1000000.0
	var got := float(cm.record_of(sid).done) - before0
	var ratio := got / maxf(real, 0.0001)
	check(ratio > 1.4 and ratio < 2.6,
		"x2: %.2f s of building per real second (%.2f s in %.2f s)" % [ratio, got, real])
	paused = true
	var before := float(main.town.construction.record_of(sid).done)
	await frames(20)
	check(absf(float(main.town.construction.record_of(sid).done) - before) < 0.000001,
		"paused: no progress (%.2f)" % float(main.town.construction.record_of(sid).done))
	paused = false
	Engine.time_scale = 1.0
	main.set_process(false)
	check(float(main.town.construction.record_of(sid).done) >= before, "unpaused: it goes on")


# --- forced = 0: today's behaviour -----------------------------------------

func _test_off() -> void:
	print("construction off: the building is there at once")
	ConstructionScript.forced = 0
	var r := _rig()   # still wired, but the switch says off
	var why: String = r.economy.try_place(cat.get_type("house"), Vector2i(2, 2))
	check(why == "", "House placed")
	check(str(r.model.get_building(r.model.building_at(Vector2i(2, 2))).type) == "house",
		"the House stands at once")
	check(r.construction.count() == 0, "no site")
	ConstructionScript.forced = 1
