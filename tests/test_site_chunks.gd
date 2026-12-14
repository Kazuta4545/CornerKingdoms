extends "res://tests/test_base.gd"
## Sites built in chunks (Jamie, 2026-12-14: "you see it get built up in chunks...
## each bit of resource that a villager is bringing to it builds it up a little
## bit more"). The finished sprite is cut into 8 x 8 px blocks (only blocks with
## something in them); the builder lays them bottom row first, each row in its
## own shuffled order (seeded by the site's cell, so two Houses differ but a
## reload does not); a site shows floor(N x progress) blocks and never more than
## what was delivered. A new block drops 3 px into place with a dust puff and a
## soft "tok" (at most about 3 a second). Delivered material not yet laid waits
## in a small pile on the site. The Market, the Barracks and the Monument have
## their own foundation and scaffold art; every other site uses the scaffold of
## its size.
##   godot --headless --path . -s res://tests/test_site_chunks.gd

const ConstructionScript := preload("res://scripts/construction.gd")
const Village := preload("res://scripts/village.gd")
const SiteChunksScript := preload("res://scripts/site_chunks.gd")
const SfxScript := preload("res://scripts/sfx.gd")

const PATH := "user://test_site_chunks.cfg"
const KEEP_AT := Vector2i(22, 38)

var m: Node


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	_test_cutting()
	_test_order()
	_test_art()
	Village.forced = 1
	ConstructionScript.forced = 1
	m = await new_main()
	_prep()
	check(m.economy.try_place(m.catalog.get_type("keep"), KEEP_AT) == "", "Keep placed")
	await _test_laid_follows_delivery()
	await _test_drop_dust_tok()
	await _test_no_pop_on_first_sight()
	await _test_pile()
	await _test_tok_limit()
	m.queue_free()
	await frames(2)
	ConstructionScript.forced = -1
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("site chunk tests")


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
	m.economy.impress_lock = Callable()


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


func site(type_id: String) -> int:
	var t: Dictionary = m.catalog.get_type(type_id)
	var at := spot(t.size)
	check(m.economy.try_place(t, at) == "", "a %s site at %s" % [type_id, at])
	return m.model.building_at(at)


## Blocks counted straight from the PNG: 8 x 8 cells with any opaque pixel.
func filled_cells(path: String) -> int:
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	var n := 0
	for by in img.get_height() / 8:
		for bx in img.get_width() / 8:
			var any := false
			for y in range(by * 8, by * 8 + 8):
				for x in range(bx * 8, bx * 8 + 8):
					if img.get_pixel(x, y).a > 0.0:
						any = true
			if any:
				n += 1
	return n


func _test_cutting() -> void:
	print("the finished sprite is cut into 8 x 8 blocks")
	for name in ["house", "woodcutter", "market", "monument"]:
		var path := "res://assets/sprites/buildings/%s.png" % name
		var tex: Texture2D = load(path)
		var blocks: Array = SiteChunksScript.blocks_of(tex)
		check(blocks.size() == filled_cells(path), "%s: one block per filled 8 x 8 cell (%d, want %d)" % [name, blocks.size(), filled_cells(path)])
		check(blocks.all(func(b): return b.size == Vector2i(8, 8) and b.position.x % 8 == 0 and b.position.y % 8 == 0),
			"%s: every block is 8 x 8 on the 8 px grid" % name)
	check(SiteChunksScript.BLOCK == 8, "the block size is 8 px (Jamie)")


func _test_order() -> void:
	print("bottom row first, each row shuffled by the site's cell")
	var tex: Texture2D = load("res://assets/sprites/buildings/house.png")
	var blocks: Array = SiteChunksScript.blocks_of(tex)
	var a: Array = SiteChunksScript.order(blocks, Vector2i(10, 12))
	var b: Array = SiteChunksScript.order(blocks, Vector2i(10, 12))
	var c: Array = SiteChunksScript.order(blocks, Vector2i(31, 7))
	check(a.size() == blocks.size(), "every block is laid once (%d)" % a.size())
	var down := true
	for i in range(1, a.size()):
		if a[i].position.y > a[i - 1].position.y:
			down = false
	check(down, "rows go bottom to top: never a lower row after a higher one")
	check(a == b, "the same cell gives the same order (a reload looks the same)")
	check(a != c, "another cell gives another order (two Houses differ)")
	var sorted := blocks.duplicate()
	sorted.sort_custom(func(p, q): return p.position.y > q.position.y or (p.position.y == q.position.y and p.position.x < q.position.x))
	check(a != sorted or c != sorted, "inside a row the order is shuffled, not plain left to right")


func _test_art() -> void:
	print("foundation and scaffold art")
	for t in ["market", "barracks", "monument"]:
		for part in ["base", "scaffold"]:
			var path := "res://assets/sprites/buildings/site_%s_%s.png" % [t, part]
			check(ResourceLoader.exists(path), "%s exists" % path)
			if ResourceLoader.exists(path):
				var tex: Texture2D = load(path)
				var want: Texture2D = load("res://assets/sprites/buildings/%s.png" % t)
				check(tex.get_size() == want.get_size(), "%s is the building's size %s" % [path, want.get_size()])
	for s in ["1x1", "2x2", "3x3"]:
		check(ResourceLoader.exists("res://assets/sprites/buildings/site_scaffold_%s.png" % s), "the %s scaffold exists" % s)


func _test_laid_follows_delivery() -> void:
	print("blocks laid = floor(N x progress), never past what was delivered")
	var c = m.town.construction
	var id := site("market")
	var n: int = m.view.site_blocks(id).size()
	check(n == filled_cells("res://assets/sprites/buildings/market.png"), "the Market site has its %d blocks" % n)
	var rec: Dictionary = c.record_of(id)
	check(m.view.site_laid(id) == 0, "nothing delivered: no block")
	c.deliver(id, "wood", 30)   # 30 of 60
	rec.done = float(rec.need)  # the work ran on
	c.advance(id, 0.0)
	check(m.view.site_laid(id) <= floori(n * c.delivered_fraction(id) + 0.00001),
		"half delivered: at most half the blocks (%d of %d)" % [m.view.site_laid(id), n])
	rec.delivered = rec.cost.duplicate()
	for f in [0.0, 0.25, 0.5, 0.75, 0.999]:
		rec.done = float(rec.need) * f
		var want := floori(n * c.fraction(id) + 0.00001)
		m.view.queue_redraw()
		await frames(2)
		check(m.view.site_laid(id) == want and int(m.view.drawn_reveal.get(id, -1)) == want,
			"%d%%: %d blocks laid and drawn (want %d, drawn %d)" % [roundi(f * 100), m.view.site_laid(id), want, int(m.view.drawn_reveal.get(id, -1))])
	check(m.economy.try_remove(m.model.get_building(id).origin) == "", "(clean up)")


func _test_drop_dust_tok() -> void:
	print("a new block drops into place with dust and a tok")
	var c = m.town.construction
	var id := site("house")
	var rec: Dictionary = c.record_of(id)
	rec.delivered = rec.cost.duplicate()
	m.view.animate = true
	await frames(2)   # the view sees the site at 0 blocks
	var fx_before: int = m.impacts.effects.size()
	var toks_before: int = m.sfx.requests.count("tok")
	rec.done = float(rec.need) * 0.2
	await frames(2)
	var drops: Dictionary = m.view.site_drops(id)
	check(not drops.is_empty(), "the new blocks are dropping (%s)" % str(drops))
	var offs := drops.values().map(func(age): return m.view.drop_offset(age))
	check(offs.all(func(o): return o >= 0 and o <= 3), "they start up to 3 px high (%s)" % str(offs))
	var dust := 0
	for i in range(fx_before, m.impacts.effects.size()):
		if str(m.impacts.effects[i].name) == "builddust":
			dust += 1
	check(dust >= 1, "a dust puff where they land (%d)" % dust)
	check(m.sfx.requests.count("tok") > toks_before, "and a tok is asked for")
	await create_timer(0.4).timeout
	check(m.view.site_drops(id).is_empty(), "0.4 s later every block has landed")
	check(m.view.drop_offset(0.0) == 3 and m.view.drop_offset(10.0) == 0, "the drop is 3 px down to 0")
	check(m.economy.try_remove(m.model.get_building(id).origin) == "", "(clean up)")


func _test_no_pop_on_first_sight() -> void:
	print("a half-built site seen for the first time (a load) does not pop")
	var c = m.town.construction
	m.view.animate = false
	var id := site("barracks")
	var rec: Dictionary = c.record_of(id)
	rec.delivered = rec.cost.duplicate()
	rec.done = float(rec.need) * 0.5
	var toks_before: int = m.sfx.requests.count("tok")
	m.view.animate = true
	await frames(3)
	check(m.view.site_drops(id).is_empty(), "no block drops: they were already there")
	check(m.sfx.requests.count("tok") == toks_before, "and no tok")
	check(m.view.site_laid(id) > 0, "(set-up) half of it is laid (%d)" % m.view.site_laid(id))
	check(m.economy.try_remove(m.model.get_building(id).origin) == "", "(clean up)")


func _test_pile() -> void:
	print("delivered material waits in a pile until it is laid")
	var c = m.town.construction
	var id := site("house")   # 15 wood
	var rec: Dictionary = c.record_of(id)
	check(m.view.site_pile(id).is_empty(), "nothing delivered: no pile")
	c.deliver(id, "wood", 10)
	rec.done = 0.0
	var pile: Dictionary = m.view.site_pile(id)
	check(pile.get("wood", 0) >= 1 and pile.keys() == ["wood"], "10 wood waiting: a pile of logs (%s)" % str(pile))
	var full: int = int(pile.get("wood", 0))
	rec.done = float(rec.need) * 0.5
	c.advance(id, 0.0)
	var half: int = int(m.view.site_pile(id).get("wood", 0))
	check(half < full, "as blocks are laid the pile shrinks (%d -> %d)" % [full, half])
	rec.done = float(rec.need) * (10.0 / 15.0)
	check(m.view.site_pile(id).get("wood", 0) == 0, "all 10 laid: the pile is gone (%s)" % str(m.view.site_pile(id)))
	var total := 0
	for k in m.view.site_pile(id):
		total += int(m.view.site_pile(id)[k])
	check(total <= 6, "never more than 6 items in a pile")
	check(m.economy.try_remove(m.model.get_building(id).origin) == "", "(clean up)")


func _test_tok_limit() -> void:
	print("the tok is soft and limited")
	check(SfxScript.SITE_SOUNDS.has("tok"), "tok is a sound (its own list)")
	check(float(SfxScript.SITE_SOUNDS.tok.db) <= -6.0, "and a quiet one (%s dB)" % str(SfxScript.SITE_SOUNDS.tok.db))
	check(ResourceLoader.exists("res://assets/sfx/tok.wav"), "tok.wav exists")
	var c = m.town.construction
	var ids := []
	for i in 3:
		var id := site("market")
		c.record_of(id).delivered = c.record_of(id).cost.duplicate()
		ids.append(id)
	m.view.animate = true
	await frames(2)
	var played_before: int = m.sfx.played.count("tok")
	var start := Time.get_ticks_msec()
	var step := 0
	while Time.get_ticks_msec() - start < 1000:
		step += 1
		for id in ids:
			var rec: Dictionary = c.record_of(id)
			rec.done = minf(float(rec.need) * 0.999, float(rec.need) * 0.02 * step)
		await process_frame
	var played: int = m.sfx.played.count("tok") - played_before
	check(played <= 4, "about 3 toks a second at most, whatever lands (%d in 1 s)" % played)
	for id in ids:
		m.economy.try_remove(m.model.get_building(id).origin)
