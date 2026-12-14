extends "res://tests/test_base.gd"
## Sites that rise (ALIVE stage 3): a building site shows its target's own
## sprite, built up from the bottom as the build goes on, with scaffold and
## dirt over the part still to come. Since the chunked build (2026-12-14) the
## sprite is laid in 8 x 8 blocks (test_site_chunks.gd): the blocks drawn are
## floor(N x progress) of its N blocks (they were pixel rows, floor(h x
## progress)), for every type the shop builds as a site (the 2 x 2 village
## Storehouse yard and the 3 x 3 Monument too), and never more than what has
## been delivered. Each load a builder delivers puts a dust puff on the site.
##   godot --headless --path . -s res://tests/test_site_rise.gd

const ConstructionScript := preload("res://scripts/construction.gd")
const Village := preload("res://scripts/village.gd")

const PATH := "user://test_site_rise.cfg"
const KEEP_AT := Vector2i(22, 38)
const POINTS := [0.0, 0.25, 0.5, 0.75, 0.999]

var m: Node


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Village.forced = 1
	ConstructionScript.forced = 1
	m = await new_main()
	_prep()
	check(m.economy.try_place(m.catalog.get_type("keep"), KEEP_AT) == "", "Keep placed")
	await _test_every_type()
	await _test_never_past_delivered()
	await _test_delivery_puff()
	m.queue_free()
	await frames(2)
	ConstructionScript.forced = -1
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("site rise tests")


func _prep() -> void:
	m.set_process(false)
	m.army.animate = false
	m.caves.set_process(false)
	m.raids.set_process(false)
	m.research.set_process(false)
	m.dungeons.set_process(false)
	m.territory.bonus = 60.0
	m.economy.base_storage = -1.0
	for r in m.economy.resources.ids:
		m.economy.resources.caps.erase(r)
		m.economy.resources.stock[r] = 5000.0
	m.economy.base_population = 200
	m.economy.impress_lock = Callable()   # the Monument asks for impressiveness
	learn(["stone_walls", "watchtowers"])   # the Gate, the Stone Wall and the Watchtower


func learn(ids: Array) -> void:
	for id in ids:
		for n in m.research.tech(str(id)).get("needs", []):
			learn([n])
		m.research.complete(str(id))


func spot(size: Vector2i) -> Vector2i:
	for ring in 30:
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring:
					continue
				var at := KEEP_AT + Vector2i(dx, dy)
				if m.model.can_place(at, size) and m.economy.check_place(m.catalog.get_type("house"), at) == "":
					return at
	return Vector2i(-1, -1)


## The blocks drawn for site `id` after a real draw of the view.
func drawn_rows(id: int) -> int:
	m.view.queue_redraw()
	await process_frame
	await process_frame
	return int(m.view.drawn_reveal.get(id, -1))


func _test_every_type() -> void:
	print("every site type: the drawn blocks are floor(N x progress)")
	var c = m.town.construction
	var types: Array = []
	for t in m.catalog.types:
		var td: Dictionary = m.catalog.get_type(str(t.id))
		if c.builds(td) and str(td.get("group", "")) != "camps":
			types.append(str(td.id))
	check(types.has("storehouse") and types.has("monument") and types.has("market"),
		"the shop's site types include the Storehouse, the Market and the Monument (%s)" % str(types))
	for type_id in types:
		var t: Dictionary = m.catalog.get_type(type_id)
		var at := spot(t.size)
		var why: String = m.economy.try_place(t, at)
		if why != "":
			check(false, "%s placed as a site at %s (%s)" % [type_id, at, why])
			continue
		var id: int = m.model.building_at(at)
		check(c.is_site(id), "%s is a site" % type_id)
		var n: int = m.view.site_blocks(id).size()
		var tex: Texture2D = m.view.site_texture(id)
		check(tex != null, "%s: the site has its target's sprite to reveal" % type_id)
		var rec: Dictionary = c.record_of(id)
		rec.delivered = rec.cost.duplicate()   # all there: only the work limits it
		var bad := []
		for f in POINTS:
			rec.done = float(rec.need) * f
			var want := floori(float(n) * c.fraction(id) + 0.00001)
			var rows: int = m.view.site_laid(id)
			var drawn: int = await drawn_rows(id)
			if rows != want or drawn != want:
				bad.append("%.2f: blocks %d drawn %d want %d" % [f, rows, drawn, want])
		check(n > 0 and bad.is_empty(), "%s (%d blocks): built = progress at 0/25/50/75/100%% %s" % [type_id, n, str(bad)])
		check(m.economy.try_remove(at) == "", "(clean up) %s site demolished" % type_id)


func _test_never_past_delivered() -> void:
	print("the reveal never passes what was delivered")
	var c = m.town.construction
	var t: Dictionary = m.catalog.get_type("market")
	var at := spot(t.size)
	check(m.economy.try_place(t, at) == "", "a Market site")
	var id: int = m.model.building_at(at)
	var rec: Dictionary = c.record_of(id)
	c.deliver(id, "wood", 30)   # 30 of 60
	rec.done = float(rec.need)   # as if the work had run on
	c.advance(id, 0.0)
	var n: int = m.view.site_blocks(id).size()
	var rows: int = m.view.site_laid(id)
	check(rows <= floori(float(n) * c.delivered_fraction(id) + 0.00001),
		"blocks %d <= the delivered %d" % [rows, floori(float(n) * c.delivered_fraction(id))])
	rec.done = float(rec.need) * 0.5
	check(m.view.site_laid(id) == n / 2, "half built: half the blocks (%d of %d)" % [m.view.site_laid(id), n])
	check(m.economy.try_remove(at) == "", "(clean up)")


func _test_delivery_puff() -> void:
	print("each delivered load puffs dust on the site")
	var c = m.town.construction
	m.economy.jobs.pool = 1
	var st := spot(Vector2i(2, 2))
	m.model.place("storehouse", st, Vector2i(2, 2))
	var t: Dictionary = m.catalog.get_type("house")
	var at := spot(t.size)
	check(m.economy.try_place(t, at) == "", "a House site")
	var id: int = m.model.building_at(at)
	var rect := Rect2(Vector2(at) * 16.0, Vector2(t.size) * 16.0)
	var puffs := 0
	var loads := 0
	var last := 0
	var time := 0.0
	while time < 90.0 and c.is_site(id):
		m.impacts.effects.clear()
		m.town.tick(1.0 / 60.0)
		time += 1.0 / 60.0
		var got := 0
		for r in c.delivered_of(id).values() if c.is_site(id) else []:
			got += int(r)
		if c.is_site(id) and got > last:
			loads += 1
			last = got
			for e in m.impacts.effects:
				if str(e.name) == "puff" and rect.grow(4).has_point(Vector2(e.at)):
					puffs += 1
					break
	check(loads >= 2, "(set-up) the House took two loads (%d)" % loads)
	check(puffs == loads, "a puff on the site with every load (%d of %d)" % [puffs, loads])
