extends SceneTree
## How long the builders take (game seconds), on the meadow map, for a House, a
## Market and a Monument: a fresh town each time, a Storehouse about 6 tiles
## from the site, plenty of stock; one builder, then a crew of three (ALIVE
## stage 2: the player's count, three idle villagers).
##   godot --headless --path . -s res://tests/probe_build_times.gd

const Village := preload("res://scripts/village.gd")
const ConstructionScript := preload("res://scripts/construction.gd")

const KEEP_AT := Vector2i(22, 38)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	SettingsStore.default_path = "user://probe_times.cfg"
	Village.forced = 1
	ConstructionScript.forced = 1
	print("type       crew  seconds  trips  (store, site, tiles apart)")
	for crew in [1, 3]:
		for type_id in ["house", "market", "monument"]:
			await measure(type_id, crew)
	ConstructionScript.forced = -1
	Village.forced = -1
	quit()


func measure(type_id: String, crew := 1) -> void:
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	await process_frame
	await process_frame
	m.set_process(false)
	var e: Economy = m.economy
	e.base_storage = -1.0
	for r in e.resources.ids:
		e.resources.caps.erase(r)
		e.resources.stock[r] = 5000.0
	e.base_population = 200
	e.impress_lock = Callable()   # the Monument asks for impressiveness: measure it anyway
	e.try_place(m.catalog.get_type("keep"), KEEP_AT)
	var w = m.view.walkers
	# A Storehouse, then a site 6 tiles from it with a way between them.
	var store_at := Vector2i(-1, -1)
	for ring in 12:
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) == ring and m.model.can_place(KEEP_AT + Vector2i(dx, dy), Vector2i(2, 2)):
					store_at = KEEP_AT + Vector2i(dx, dy)
		if store_at != Vector2i(-1, -1):
			break
	var store: int = m.model.place("storehouse", store_at, Vector2i(2, 2))
	e.jobs.pool = crew
	m.town.set_builders_wanted(crew)
	var t: Dictionary = m.catalog.get_type(type_id)
	var site_at := Vector2i(-1, -1)
	var dist := 0
	for want in [6, 5, 7, 4, 3]:
		for dy in range(-want, want + 1):
			for dx in range(-want, want + 1):
				if maxi(absi(dx), absi(dy)) != want:
					continue
				var cand := store_at + Vector2i(dx, dy)
				if not m.model.can_place(cand, t.size):
					continue
				if e.try_place(t, cand) != "":
					continue
				var id: int = m.model.building_at(cand)
				var one: Array[int] = [store]
				if not m.view.carriers.route_for(id, one).is_empty():
					site_at = cand
					dist = want
					break
			if site_at != Vector2i(-1, -1):
				break
		if site_at != Vector2i(-1, -1):
			break
	if site_at == Vector2i(-1, -1):
		print("%s: no spot 6 tiles off" % type_id)
		m.queue_free()
		return
	var site: int = m.model.building_at(site_at)
	
	var legs := 0
	var prev := {}
	var b = m.view.builders
	var t0 := 0.0
	var dt := 1.0 / 60.0
	while t0 < 2000.0:
		m.town.tick(dt)
		t0 += dt
		for mem in b.crew:
			if str(prev.get(mem, "")) != mem.state:
				if mem.state == "to_depot":
					legs += 1
				prev[mem] = mem.state
		var bid: int = m.model.building_at(site_at)
		if bid != 0 and str(m.model.get_building(bid).type) == type_id:
			break
	print("%-10s %4d  %7.1f  %5d  (store %s, site %s, %d tiles)" % [type_id, crew, t0, legs,
		str(store_at), str(site_at), dist])
	m.queue_free()
	await process_frame
