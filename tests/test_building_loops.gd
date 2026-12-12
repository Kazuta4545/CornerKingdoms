extends "res://tests/test_base.gd"
## Every building breathes (ALIVE stage 5): one small loop per building type,
## drawn by scripts/grid_view.gd over the building's sprite, its numbers and
## places in data/ambience.json "loops" (keyed by the sprite the type shows, so
## the Storehouse, its village yard and the old small Storehouse are all there).
##  - Every type in data/buildings.json (buildings, legacy, camps; base and
##    village mode) has a loop whose frames exist: 2-4 frames, 0.4-1.5 s each.
##    Building sites (construction) have none.
##  - A producer (it produces or has workers) loops only while it is busy:
##    working, someone in it, its buffer not full.
##  - Each building starts at its own phase (from its id); roads, ponds and
##    wall sections carry a loop only on some tiles ("every").
##  - grid_view.animate = false freezes them; buildings off the screen are not
##    drawn; Settings > Ambience off = none (and the House's old smoke is back);
##    off in every -s script.
##   godot --headless --path . -s res://tests/test_building_loops.gd

const Village := preload("res://scripts/village.gd")
const ConstructionScript := preload("res://scripts/construction.gd")
const TreesScript := preload("res://scripts/trees.gd")
const DATA := "res://data/ambience.json"
const LOOP_DIR := "res://assets/sprites/loops/"
const PATH := "user://test_building_loops.cfg"
const KEEP_AT := Vector2i(22, 38)

var m: Node
var Amb = null
var placed := {}   # type id -> building id


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	var data = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	check(data is Dictionary and data.get("loops") is Dictionary, "data/ambience.json has \"loops\"")
	Amb = load("res://scripts/ambience.gd")
	if not (data is Dictionary) or not (data.get("loops") is Dictionary):
		finish("building loop tests")
		return
	var loops: Dictionary = data.loops
	_test_every_type(loops, false)
	_test_every_type(loops, true)
	_test_art(loops)

	# --- A -s script: no loop, the House keeps its old smoke ----------------
	Village.forced = 1
	m = await new_main()
	_prep()
	var hid := _place("house")
	await redraw()
	check(not m.view.loops_on(), "a -s script: loops are off")
	check(hid >= 0 and m.view.loop_frame(hid) == -1, "a -s script: the House has no loop")
	check(m.view.drawn_loops.is_empty(), "a -s script: no loop is drawn")
	check(m.view.drawn_fx > 0, "a -s script: the House's old smoke is drawn")
	m.queue_free()
	await frames(2)

	# --- Forced on (the real game), village mode, trees for the Woodcutter --
	Amb.forced = 1
	TreesScript.forced = 1
	m = await new_main()
	_prep()
	check(m.view.loops_on(), "forced on: loops are on")
	await _test_drawn_types(loops)
	await _test_producers()
	await _test_phase(loops)
	await _test_freeze()
	await _test_sparse(loops)
	await _test_cull()
	await _test_toggle()
	m.queue_free()
	await frames(2)

	# --- A building site has no loop ----------------------------------------
	ConstructionScript.forced = 1
	m = await new_main()
	_prep()
	await _test_site()
	m.queue_free()
	await frames(2)
	ConstructionScript.forced = -1
	TreesScript.forced = -1
	Amb.forced = -1
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("building loop tests")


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
	if m.economy.jobs != null:
		m.economy.jobs.pool = 40   # enough villagers for every job slot
	m.economy.impress_lock = Callable()   # the Monument asks for impressiveness
	learn(["stone_walls", "watchtowers"])
	m.camera.set_cam(KEEP_AT * 16 - Vector2i(160, 96))
	placed.clear()
	if m.model.building_at(KEEP_AT) == GridModel.NO_BUILDING:
		check(m.economy.try_place(m.catalog.get_type("keep"), KEEP_AT) == "", "Keep placed")
		placed["keep"] = m.model.building_at(KEEP_AT)


func learn(ids: Array) -> void:
	for id in ids:
		for n in m.research.tech(str(id)).get("needs", []):
			learn([n])
		m.research.complete(str(id))


func spot(size: Vector2i, from := KEEP_AT) -> Vector2i:
	for ring in 30:
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring:
					continue
				var at := from + Vector2i(dx, dy)
				if m.model.can_place(at, size) and m.economy.check_place(m.catalog.get_type("house"), at) == "":
					return at
	return Vector2i(-1, -1)


## Places `type_id` (the shop's rules) near the Keep; its id, or -1.
func _place(type_id: String, from := KEEP_AT) -> int:
	var t: Dictionary = m.catalog.get_type(type_id)
	var at := spot(t.size, from)
	var why: String = m.economy.try_place(t, at)
	if why != "":
		check(false, "%s placed at %s (%s)" % [type_id, at, why])
		return -1
	return m.model.building_at(at)


func redraw() -> void:
	m.view.queue_redraw()
	await process_frame
	await process_frame


func _is_producer(t: Dictionary) -> bool:
	return t.has("produces") or int(t.get("workers", 0)) > 0


# --- The data and the art ---------------------------------------------------------

func _test_every_type(loops: Dictionary, village: bool) -> void:
	print("every type has a loop (%s mode)" % ("village" if village else "base"))
	Village.forced = 1 if village else 0
	var cat := BuildingCatalog.load_from("res://data/buildings.json")
	Village.forced = -1
	var missing := []
	var bad := []
	var seen := 0
	for t in cat.types + cat.extra_types:
		var id := str(t.id)
		if id == "site":
			continue   # a building site: no loop (the site rises instead)
		seen += 1
		var key := cat.sprite_of(id)
		if not loops.has(key):
			missing.append("%s (%s)" % [id, key])
			continue
		var l: Dictionary = loops[key]
		var n := int(l.get("frames", 0))
		var s := float(l.get("frame_s", 0.0))
		var at: Array = l.get("at", [])
		if n < 2 or n > 4:
			bad.append("%s: %d frames" % [key, n])
		if s < 0.4 or s > 1.5:
			bad.append("%s: %.2f s a frame" % [key, s])
		if at.is_empty():
			bad.append("%s: no place" % key)
		if int(l.get("every", 1)) < 1:
			bad.append("%s: every < 1" % key)
	var want := 20 if village else 19   # the Monument is village only
	check(seen >= want, "the types are read (%d)" % seen)
	check(missing.is_empty(), "every type has a loop %s" % str(missing))
	check(bad.is_empty(), "2-4 frames, 0.4-1.5 s each, at least one place %s" % str(bad))


func _test_art(loops: Dictionary) -> void:
	print("the art: every loop frame exists and is imported (tools/make_sprites.py)")
	var missing := []
	for key in loops:
		var l: Dictionary = loops[key]
		for f in int(l.get("frames", 0)):
			var p := LOOP_DIR + "%s_%d.png" % [str(l.get("art", key)), f]
			if not ResourceLoader.exists(p):
				missing.append(p)
	check(missing.is_empty(), "every frame is there %s" % str(missing))
	print("the atlas: every frame in loops/atlas.png at the place loops/atlas.json says")
	var map = JSON.parse_string(FileAccess.get_file_as_string(LOOP_DIR + "atlas.json"))
	var atlas: Texture2D = load(LOOP_DIR + "atlas.png") if ResourceLoader.exists(LOOP_DIR + "atlas.png") else null
	check(map is Dictionary and atlas != null, "loops/atlas.png and loops/atlas.json are there")
	if not (map is Dictionary) or atlas == null:
		return
	var aimg := atlas.get_image()
	var bad := []
	for key in loops:
		var l: Dictionary = loops[key]
		var art := str(l.get("art", key))
		var regions: Array = map.get(art, [])
		if regions.size() < int(l.get("frames", 0)):
			bad.append("%s: %d regions" % [art, regions.size()])
			continue
		for f in int(l.get("frames", 0)):
			var r: Array = regions[f]
			var p := LOOP_DIR + "%s_%d.png" % [art, f]
			if not ResourceLoader.exists(p):
				continue
			var fimg: Image = load(p).get_image()
			if fimg == null or aimg == null:
				continue
			if fimg.get_size() != Vector2i(int(r[2]), int(r[3])):
				bad.append("%s_%d: size %s vs %s" % [art, f, fimg.get_size(), r])
				continue
			var same := true
			for y in fimg.get_height():
				for x in fimg.get_width():
					var a := fimg.get_pixel(x, y)
					var b := aimg.get_pixel(int(r[0]) + x, int(r[1]) + y)
					if (a.a > 0.0 or b.a > 0.0) and a != b:   # clear is clear (the import's alpha border)
						same = false
			if not same:
				bad.append("%s_%d: pixels differ" % [art, f])
	check(bad.is_empty(), "each frame's region holds its pixels %s" % str(bad))


# --- In the game ------------------------------------------------------------------

func _test_drawn_types(loops: Dictionary) -> void:
	print("every type placed in the village draws its loop")
	m.economy.jobs.fill_all()
	for t in m.catalog.types:
		var id := str(t.id)
		if placed.has(id) or id == "road" or id == "pond" or id == "wall" or id == "stone_wall":
			continue   # the ground pieces and wall lines: _test_sparse
		var bid := _place(id)
		if bid >= 0:
			placed[id] = bid
	# Not in the shop: the won camp's hall and the old saves' small Storehouse.
	for id in ["camp_hall", "small_storehouse"]:
		var t: Dictionary = m.catalog.get_type(id)
		var at := spot(t.size)
		var bid: int = m.model.place(id, at, t.size)
		if bid != GridModel.NO_BUILDING:
			placed[id] = bid
	var wc: int = placed.get("woodcutter", -1)
	if wc >= 0:   # a grown tree beside it: the Woodcutter has its source
		var o: Vector2i = m.model.get_building(wc).origin
		for c in [o + Vector2i(1, 0), o + Vector2i(-1, 0), o + Vector2i(0, 1), o + Vector2i(0, -1), o + Vector2i(2, 0)]:
			if m.model.can_place(c, Vector2i.ONE) and m.town.trees.add_tree(c):
				break
	m.economy.jobs.fill_all()
	await redraw()
	var bad := []
	for id in placed:
		var bid: int = placed[id]
		var t: Dictionary = m.catalog.get_type(id)
		var busy: bool = not _is_producer(t) or m.economy.is_busy(bid)
		if not busy:
			bad.append("%s is not busy (working %s factor %.2f pool %d employed %d full %s)" % [id, m.economy.is_working(bid), m.economy._factor(bid), m.economy.jobs.pool, m.economy.jobs.employed(), m.economy.buffer_full(bid)])
			continue
		var key: String = m.catalog.sprite_of(id)
		if m.view.loop_frame(bid) < 0 or not m.view.drawn_loops.has(bid):
			bad.append("%s (%s): frame %d drawn %s" % [id, key, m.view.loop_frame(bid), m.view.drawn_loops.has(bid)])
	check(placed.size() >= 16, "the types are placed (%d: %s)" % [placed.size(), str(placed.keys())])
	check(bad.is_empty(), "each draws its loop %s" % str(bad))
	if placed.has("house"):
		check(m.view.drawn_fx == 0, "loops on: the House's old smoke gives way to its loop")


func _test_producers() -> void:
	print("a producer loops only while busy")
	for id in ["farm", "woodcutter", "quarry", "market"]:
		if not placed.has(id):
			check(false, "%s placed" % id)
			continue
		var bid: int = placed[id]
		var job: String = m.economy.jobs.job_of(m.catalog.get_type(id))
		var keep: int = m.economy.jobs.count(job)
		m.economy.jobs.set_count(job, 0)
		await redraw()
		check(not m.economy.is_busy(bid), "%s with nobody in it is idle" % id)
		check(m.view.loop_frame(bid) == -1 and not m.view.drawn_loops.has(bid), "%s idle: no loop" % id)
		m.economy.jobs.set_count(job, maxi(keep, 1))
		await redraw()
		check(m.economy.is_busy(bid), "%s staffed is busy" % id)
		check(m.view.loop_frame(bid) >= 0 and m.view.drawn_loops.has(bid), "%s busy: it loops" % id)
	if placed.has("market"):   # hungry: only the food makers work
		var bid: int = placed.market
		var food: float = m.economy.resources.stock.food
		m.economy.resources.stock.food = 0.0
		await redraw()
		check(not m.economy.is_working(bid) and m.view.loop_frame(bid) == -1, "a hungry town: the Market stops, so does its loop")
		m.economy.resources.stock.food = food
		await redraw()
		check(m.view.loop_frame(bid) >= 0, "fed again: the Market loops")


func _test_phase(loops: Dictionary) -> void:
	print("each building at its own phase, at the data's pace")
	var ids := [placed.get("house", -1)]
	for i in 3:
		ids.append(_place("house"))
	m.view.anim_time = 100.0
	await redraw()
	var phases := {}
	var frames_now := {}
	for bid in ids:
		phases[snappedf(m.view.loop_phase(bid), 0.001)] = true
		frames_now[m.view.loop_frame(bid)] = true
	check(phases.size() == ids.size(), "four Houses, four phases (%s)" % str(phases.keys()))
	check(frames_now.size() >= 2, "they do not all show the same frame (%s)" % str(frames_now.keys()))
	var l: Dictionary = loops.house
	var n := int(l.frames)
	var s := float(l.frame_s)
	var bid: int = ids[0]
	var bad := []
	for k in 6:
		m.view.anim_time = 100.0 + s * k + s * 0.5
		var want: int = (int(m.view.loop_frame_at(bid, 100.0 + s * 0.5)) + k) % n
		if m.view.loop_frame(bid) != want:
			bad.append("%d: %d want %d" % [k, m.view.loop_frame(bid), want])
	check(bad.is_empty(), "one frame every %.2f s, round the %d frames %s" % [s, n, str(bad)])


func _test_freeze() -> void:
	print("animate = false freezes every loop")
	m.view.animate = false
	m.view.anim_time = 50.0
	await redraw()
	var before: Dictionary = m.view.drawn_loops.duplicate(true)
	await frames(30)
	await redraw()
	check(not before.is_empty() and m.view.drawn_loops == before, "frozen: the same frames after 30 frames")
	check(is_equal_approx(m.view.anim_time, 50.0), "frozen: the clock stands")
	m.view.animate = true
	var t0: float = m.view.anim_time
	await frames(5)
	check(m.view.anim_time > t0, "animate again: the clock runs")


func _test_sparse(loops: Dictionary) -> void:
	print("roads, ponds and wall lines: a loop on some tiles only")
	for id in ["road", "pond", "wall", "stone_wall"]:
		var every := int(loops[m.catalog.sprite_of(id)].get("every", 1))
		check(every > 1, "%s: one in %d" % [id, every])
		var ids := []
		for i in 40:
			var bid := _place(id, KEEP_AT + Vector2i(0, 8))
			if bid < 0:
				break
			ids.append(bid)
		await redraw()
		var on := 0
		var stable := true
		for bid in ids:
			var f: int = m.view.loop_frame(bid)
			if f >= 0:
				on += 1
			if (f >= 0) != m.view.has_loop_tile(bid):
				stable = false
		var want := float(ids.size()) / float(every)
		check(ids.size() == 40, "40 %s tiles placed" % id)
		check(on >= 1 and float(on) <= want * 2.5 + 1.0, "%s: %d of %d carry a loop (about %.0f)" % [id, on, ids.size(), want])
		check(stable, "%s: which tiles carry it follows the tile" % id)
		for bid in ids:
			m.economy.try_remove(m.model.get_building(bid).origin)


func _test_cull() -> void:
	print("buildings off the screen draw no loop")
	m.camera.set_cam(Vector2i(0, 0))
	await redraw()
	var vr: Rect2 = m.ambience.view_rect()
	var off := 0
	var drawn_off := []
	for id in placed:
		var bid: int = placed[id]
		var info: Dictionary = m.model.get_building(bid)
		var r := Rect2(Vector2(info.origin * 16), Vector2(info.size * 16)).grow(16)
		if not r.intersects(vr):
			off += 1
			if m.view.drawn_loops.has(bid):
				drawn_off.append(id)
	check(off >= 5, "the camera at the top: %d buildings are off the screen" % off)
	check(drawn_off.is_empty(), "none of them is drawn %s" % str(drawn_off))
	m.camera.set_cam(KEEP_AT * 16 - Vector2i(160, 96))
	await redraw()
	check(m.view.drawn_loops.has(placed.get("keep", -1)), "back over the Keep: its loop is drawn")


func _test_toggle() -> void:
	print("Settings > Ambience off: no loop, the House's old smoke back")
	m.set_ambience(false)
	await redraw()
	check(not m.view.loops_on(), "off: loops are off")
	check(m.view.drawn_loops.is_empty(), "off: no loop drawn")
	check(m.view.loop_frame(placed.get("house", -1)) == -1, "off: the House has no loop")
	check(m.view.drawn_fx > 0, "off: the House's old smoke is drawn")
	m.set_ambience(true)
	await redraw()
	check(m.view.loops_on() and not m.view.drawn_loops.is_empty(), "on again: loops are back")


func _test_site() -> void:
	print("a building site has no loop")
	var bid := _place("house")
	check(bid >= 0 and m.town.construction.is_site(bid), "the House is a site")
	await redraw()
	check(m.view.loop_frame(bid) == -1 and not m.view.drawn_loops.has(bid), "the site has no loop")
