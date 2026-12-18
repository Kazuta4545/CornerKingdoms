extends "res://tests/test_base.gd"
## Dusk C-life (K19 + step 15): villager torches, the 1-in-20 smoker, crows,
## pond life, falling leaves, moths, impact stack, trauma shake, footstep dust
## and prints, readable floating numbers, tap ripple and brackets, count-up
## stock numbers, and the town as a refuge. Run:
##   godot --headless --path . -s res://tests/test_dusk_life.gd
## Uses user://test_dusk_life.cfg, never the real settings.

const PATH := "user://test_dusk_life.cfg"
const LIFE := "res://scripts/life_fx.gd"
const Village := preload("res://scripts/village.gd")
const DayNight := preload("res://scripts/day_night.gd")
const TreesScript := preload("res://scripts/trees.gd")
const WeatherScript := preload("res://scripts/weather.gd")
const KEEP_AT := Vector2i(22, 38)
const DAY := 180.0
const DUSK := 390.0
const NIGHT := 480.0
const DAWN := 570.0

var main: Node
var lf_script: GDScript = null


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Look.reset()
	Look.touch_override = 0
	check(ResourceLoader.exists(LIFE), "scripts/life_fx.gd exists")
	if ResourceLoader.exists(LIFE):
		lf_script = load(LIFE)
		check(lf_script != null and lf_script.has_method("is_smoker"), "life_fx.gd has the smoker rule")
	if lf_script == null or not lf_script.has_method("is_smoker"):
		finish("dusk life tests")
		return
	var LifeScript = lf_script
	LifeScript.forced = 1
	Village.forced = 1
	DayNight.forced = 1
	TreesScript.forced = 1
	main = await new_main()
	_prep(main)
	_test_smoker_rule(LifeScript)
	_test_ids(LifeScript)
	_test_torches(main, LifeScript)
	_test_lights(main, LifeScript)
	_test_save(main, LifeScript)
	_test_world_life(main, LifeScript)
	_test_tap_ring(main)
	_test_impacts(main)
	_test_shake(main)
	_test_footsteps(main)
	_test_float_numbers(main)
	_test_brackets(main)
	await	_test_stock_count_up(main)
	_test_refuge(main)
	# PART2_TESTS (enabled as each feature lands)
	main.queue_free()
	await frames(2)
	WeatherScript.reset()
	LifeScript.forced = -1
	Village.forced = -1
	DayNight.forced = -1
	TreesScript.forced = -1
	Look.reset()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("dusk life tests")


## A town with a Keep, Houses, a Farm, a Woodcutter, a Storehouse and a Quarry
## (walkers and carriers), plenty of stock, territory bonus so placement is
## free, and the clock driven by hand.
func _prep(m: Node) -> void:
	m.set_process(false)
	m.caves.set_process(false)
	m.raids.set_process(false)
	m.army.animate = false
	if m.get("day_night") != null:
		m.day_night.set_process(false)
	m.territory.bonus = 60.0
	m.territory._dirty = true
	for r in m.economy.resources.ids:
		m.economy.resources.stock[r] = 9999.0
	m.economy.base_storage = -1.0
	m.economy.update_caps()
	m.economy.base_population = 60
	var why: String = m.economy.try_place(m.catalog.get_type("keep"), KEEP_AT)
	if why != "":
		print("  keep at %s: %s" % [KEEP_AT, why])
	var want := ["house", "house", "farm", "house", "storehouse", "house", "woodcutter", "quarry", "house"]
	var placed := 0
	for ring in range(3, 10):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if placed >= want.size() or maxi(absi(dx), absi(dy)) != ring:
					continue
				var at := KEEP_AT + Vector2i(dx, dy)
				if m.economy.try_place(m.catalog.get_type(want[placed]), at) == "":
					placed += 1
	print("  town: %d buildings placed, %d walkers" % [placed, m.view.walkers.walkers.size()])
	# Village mode: fill the job slots so the villagers walk.
	if m.economy.jobs != null:
		m.economy.jobs.pool = 20
		m.economy.jobs.fill_all()
		m.view.walkers.replan()
	print("  town after jobs: %d walkers, %d carriers" % [m.view.walkers.walkers.size(),
		m.view.carriers.carriers.size() if m.view.get("carriers") != null else -1])


func _test_smoker_rule(LifeScript) -> void:
	var n := 0
	var same := true
	for i in 1000:
		var a: bool = LifeScript.is_smoker(i)
		var b: bool = LifeScript.is_smoker(i)
		if a != b:
			same = false
		if a:
			n += 1
	check(n >= 45 and n <= 55, "1 in 20 villagers smokes: %d of 1000 ids" % n)
	check(same, "the same id always gets the same answer")
	var direct := true
	for i in 200:
		var want := absi(hash(hash(i))) % 20 == 0
		if LifeScript.is_smoker(i) != want:
			direct = false
	check(direct, "the rule is hash(villager id) % 20 == 0")


func _test_ids(LifeScript) -> void:
	var walkers: Array = main.view.walkers.walkers
	check(not walkers.is_empty(), "villagers walk (%d)" % walkers.size())
	var same := true
	for w in walkers:
		var a: int = LifeScript.walker_id(w)
		var b: int = LifeScript.walker_id(w)
		if a != b or LifeScript.is_smoker(a) != LifeScript.is_smoker(b):
			same = false
	check(same and not walkers.is_empty(), "a walker's id is stable and picks its smoker answer")
	var carriers: Array = []
	if main.view.get("carriers") != null:
		carriers = main.view.carriers.carriers
	for c in carriers:
		var a: int = LifeScript.carrier_id(c)
		var b: int = LifeScript.carrier_id(c)
		check(a == b and LifeScript.is_smoker(a) == LifeScript.is_smoker(b),
			"a carrier's id is stable and picks its smoker answer")


func _walking_positions(m: Node) -> void:
	var view: Rect2 = m.day_night.world_view()
	var centre: Vector2 = view.get_center()
	var i := 0
	for w in m.view.walkers.walkers:
		w.wait = 0.0
		w.pos = centre + Vector2(-24 + 12 * i, -6 + 4 * (i % 3))
		i += 1
	if m.view.get("carriers") != null:
		for c in m.view.carriers.carriers:
			c.idle = false
			c.wait = 0.0
			c.pos = centre + Vector2(24 - 12 * i, 6)


func _set_parts(m: Node, t: float) -> void:
	m.day_night.time = t
	m.day_night.load_time(t)
	m.day_night._update_look()


func _test_torches(m: Node, LifeScript) -> void:
	var lf = m.get("life_fx")
	check(lf != null, "main has a life_fx node")
	if lf == null:
		return
	_walking_positions(m)
	Look.lights_level = "full"
	Look.lights_now = "full"
	_set_parts(m, DAY)
	check(is_zero_approx(lf.torch_k()), "day: no torch (k %.2f)" % lf.torch_k())
	check(lf.torch_now().is_empty(), "day: no villager holds a torch")
	_set_parts(m, NIGHT)
	check(is_equal_approx(lf.torch_k(), 1.0), "night: torch at full strength (k %.2f)" % lf.torch_k())
	var at_night: Array = lf.torch_now()
	check(at_night.size() >= 1, "night: walking villagers carry torches (%d)" % at_night.size())
	check(at_night.all(func(t): return (t.pos as Vector2).distance_to(lf.view_rect().get_center()) < 200.0),
		"the torches are at their holders in the view")
	_set_parts(m, DUSK)
	var kd: float = lf.torch_k()
	check(kd > 0.0 and kd < 1.0, "dusk: the torch is partly faded in (k %.2f)" % kd)
	_set_parts(m, DAWN)
	var ka: float = lf.torch_k()
	check(ka > 0.0 and ka < 1.0, "dawn: the torch is partly faded out (k %.2f)" % ka)
	# Idle villagers indoors carry none.
	_set_parts(m, NIGHT)
	for w in m.view.walkers.walkers:
		w.wait = 3.0
	var idle_walker_torch: bool = lf.torch_now().any(func(t): return str(t.get("kind", "")) == "walker")
	check(not idle_walker_torch, "idle villagers (inside) carry no torch")
	_walking_positions(m)
	# Lights = Off: no flame, no glow.
	Look.lights_level = "off"
	Look.lights_now = "off"
	check(is_zero_approx(lf.torch_k()) and lf.torch_now().is_empty(), "Lights = Off: no torch")
	Look.lights_level = "full"
	Look.lights_now = "full"
	_set_parts(m, NIGHT)
	check(not lf.torch_now().is_empty(), "Lights = Full: the torches come back")


func _test_lights(m: Node, LifeScript) -> void:
	if m.get("life_fx") == null or m.day_night.get("glows") == null:
		check(false, "life_fx and lights.gd are built")
		return
	_walking_positions(m)
	Look.lights_level = "full"
	Look.lights_now = "full"
	_set_parts(m, NIGHT)
	var glows = m.day_night.glows
	var hand: Array = glows.sources.filter(func(s): return bool(s.get("hand", false)))
	check(hand.size() <= 2, "at most 2 villager hand-torch sources at Full (%d)" % hand.size())
	check(hand.size() == 2, "the 2 villagers nearest the camera carry the 2 light candidates (%d)" % hand.size())
	var real_hand := 0
	for it in glows._real_plan():
		if bool((it.get("source", {}) as Dictionary).get("hand", false)):
			real_hand += 1
	check(real_hand <= 2, "at most 2 real lights from villagers at Full (%d)" % real_hand)
	# Simple: glow sprites only, never a real villager light.
	Look.lights_level = "simple"
	Look.lights_now = "simple"
	_set_parts(m, NIGHT)
	hand = glows.sources.filter(func(s): return bool(s.get("hand", false)))
	check(hand.is_empty(), "Simple: no villager real-light candidates (%d)" % hand.size())
	Look.lights_level = "full"
	Look.lights_now = "full"
	_set_parts(m, NIGHT)


func _test_save(m: Node, LifeScript) -> void:
	var lf = m.get("life_fx")
	if lf == null:
		return
	_set_parts(m, NIGHT)
	_walking_positions(m)
	var before: Dictionary = m.collect_state()
	var keys_before: Array = before.keys()
	keys_before.sort()
	lf.set_time(200.0)
	lf.torch_now()
	lf.smokers_now()
	lf.crows_now()
	lf.pond_now()
	lf.leaves_now()
	lf.moths_now()
	var after: Dictionary = m.collect_state()
	var keys_after: Array = after.keys()
	keys_after.sort()
	check(keys_before == keys_after, "life effects add no key to the save (%s)" % str(keys_after))
	check(JSON.stringify(before) == JSON.stringify(after), "life effects change nothing in the save")


func _test_world_life(m: Node, LifeScript) -> void:
	var lf = m.get("life_fx")
	if lf == null:
		return
	WeatherScript.pinned = ""
	# W9 falling leaves: only grown trees in view, at most 6.
	lf.set_time(1000.0)
	var leaves: Array = lf.leaves_now()
	check(leaves.size() <= 6, "at most 6 leaves fall at once (%d)" % leaves.size())
	# W9 happens on some time within 25 s for the trees in view (single leaf per tree).
	var seen := false
	for t in range(0, 120):
		lf.set_time(1000.0 + float(t) * 0.25)
		if not lf.leaves_now().is_empty():
			seen = true
			break
	check(seen, "trees in view drop a leaf within half a minute")
	# W3 pond life: only on water, never on ice (tundra).
	lf.set_time(500.0)
	var pond: Array = lf.pond_now()
	check(lf.pond_allowed() == (not lf.is_ice_map()), "pond life is off on ice maps only")
	# Moths near torches at night only.
	_set_parts(m, DAY)
	lf.set_time(1000.0)
	check(lf.moths_now().is_empty(), "day: no moths")
	_set_parts(m, NIGHT)
	lf.set_time(1000.0)
	check(not lf.moths_now().is_empty(), "night: moths flit near the torches (%d)" % lf.moths_now().size())
	# Crows by day only.
	_set_parts(m, DAY)
	var crow_seen := false
	for t in range(0, 160):
		lf.set_time(float(t) * 0.5)
		if not lf.crows_now().is_empty():
			crow_seen = true
			break
	check(crow_seen, "crows cross the view by day")
	_set_parts(m, NIGHT)
	var night_crow := false
	for t in range(0, 100):
		lf.set_time(700.0 + float(t) * 0.5)
		if not lf.crows_now().is_empty():
			night_crow = true
	check(not night_crow, "no crows at night")
	# Moths stop moving under Reduce motion? They stay, just still.
	Look.effects = false
	check(lf.moths_now().is_empty() and lf.crows_now().is_empty() and lf.leaves_now().is_empty(),
		"Effects off: no moths, crows or leaves")
	Look.effects = true


func _test_impacts(m: Node) -> void:
	# D1 layered impact stack: sparks (0 s), dust (0.05 s) and debris (0.1 s).
	m.vfx.set_process(false)
	m.vfx.clear()
	var a: Dictionary = m.army.spawn("melee", Vector2i(24, 40))
	if a.is_empty():
		check(false, "a soldier for the impact test")
		return
	var at: Vector2 = Vector2(a.pos) + Vector2(0, -4)
	m.vfx.emit_hit(at, Vector2.RIGHT)
	var sparks := 0
	var delayed := 0
	for p in m.vfx.parts:
		if float(p.life) > 0.0:
			if float(p.delay) > 0.0:
				delayed += 1
			else:
				sparks += 1
	check(sparks == 4 and delayed >= 4, "a melee hit layers 4 sparks plus delayed dust and debris (%d + %d)" % [sparks, delayed])
	m.vfx.clear()
	# The 16 px dust ring of a falling building.
	m.vfx.emit_debris(Rect2(300, 400, 32, 32), "house")
	var rings: Array = m.vfx.parts.filter(func(p): return float(p.life) > 0.0 and bool(p.get("ring", false)))
	check(rings.size() == 1, "a falling building adds one wide dust ring (%d)" % rings.size())
	m.vfx.clear()
	Look.reduce_motion = true
	m.vfx.emit_hit(at, Vector2.RIGHT)
	var debris_motion := 0
	for p in m.vfx.parts:
		if float(p.life) > 0.0 and float(p.delay) >= 0.1:
			debris_motion += 1
	check(debris_motion == 0, "Reduce motion: no falling debris layer")
	m.vfx.clear()
	Look.reset()
	m.army.kill(a)
	m.vfx.clear()


func _test_shake(m: Node) -> void:
	# D2 trauma shake: amplitude is trauma^2 * 3 whole pixels, drains cleanly.
	m.army.animate = true
	m.settings.screen_shake = true
	m.camera.offset = Vector2.ZERO
	m.impacts.add_trauma(0.25)
	m.impacts.step(0.0)
	check(m.camera.offset != Vector2.ZERO and absf(m.camera.offset.x) <= 1.0 and absf(m.camera.offset.y) <= 1.0,
		"a small hit gives a single 1 px nudge (%s)" % str(m.camera.offset))
	m.impacts.step(1.0)
	check(m.camera.offset == Vector2.ZERO, "the trauma drains out and the offset returns to 0")
	m.impacts.add_trauma(0.6)
	m.impacts.step(0.0)
	var peak: Vector2 = m.camera.offset
	check(maxf(absf(peak.x), absf(peak.y)) >= 1.0, "a falling Keep rattles (%s)" % str(peak))
	m.impacts.step(1.0)
	m.camera.offset = Vector2.ZERO
	Look.reduce_motion = true
	m.impacts.add_trauma(1.0)
	check(m.camera.offset == Vector2.ZERO, "Reduce motion: no trauma shake")
	Look.reset()
	m.camera.offset = Vector2.ZERO
	m.army.animate = false


func _test_footsteps(m: Node) -> void:
	# D4: walkers kick dust and leave prints that fade in 4 s; nothing in sims.
	var wk = m.view.walkers
	check(wk.vfx == m.vfx, "the town's walkers share the vfx layer")
	if wk.walkers.is_empty():
		check(false, "a walker for the footstep test")
		return
	var w: Dictionary = wk.walkers[0]
	w.wait = 0.0
	m.vfx.set_process(false)
	m.vfx.clear()
	for i in 120:
		wk.step(w, 1.0 / 60.0)
		if m.vfx.prints.size() > 0:
			break
	m.vfx.step(0.0)
	check(m.vfx.live > 0, "a walking villager kicks dust (%d)" % m.vfx.live)
	check(m.vfx.prints.size() > 0, "and leaves a print (%d)" % m.vfx.prints.size())
	check(m.vfx.prints.size() <= m.vfx.PRINT_CAP, "at most %d prints at once" % m.vfx.PRINT_CAP)
	m.vfx.step(5.0)
	check(m.vfx.prints.is_empty(), "prints fade out in 4 s")
	# The ground colour comes from the map's biome (meadow: green1).
	var col: Color = m.vfx.ground_col()
	check(col == Color("22392c"), "meadow steps are green1 (%s)" % str(col))
	check(m.vfx.ground_col_for("tundra") == Color("dedcd6"), "tundra steps are white")
	check(m.vfx.ground_col_for("desert") == Color("938d69"), "desert steps are brown4")
	# Reduce motion and Effects off: nothing.
	m.vfx.clear()
	Look.reduce_motion = true
	for i in 60:
		wk.step(w, 1.0 / 60.0)
	check(m.vfx.live == 0 and m.vfx.prints.is_empty(), "Reduce motion: no footstep dust or prints")
	Look.reduce_motion = false
	Look.effects = false
	for i in 60:
		wk.step(w, 1.0 / 60.0)
	check(m.vfx.live == 0 and m.vfx.prints.is_empty(), "Effects off: no footstep dust or prints")
	Look.reset()
	m.vfx.clear()


func _test_float_numbers(m: Node) -> void:
	if m.get("world_fx") == null:
		check(false, "world_fx is built")
		return
	var wf = m.world_fx
	wf._floats.clear()
	wf.spawn("+5 Wood", Vector2(300, 400))
	wf.spawn("+5 Wood", Vector2(300, 400))
	check(wf._floats.size() == 2, "two float texts on the same spot")
	if wf._floats.size() == 2:
		check(is_equal_approx(float(wf._floats[0].at.y), 400.0), "the first float stays where it was")
		check(is_equal_approx(float(wf._floats[1].at.y), 395.0), "the next one stacks 5 px up (%.0f)" % float(wf._floats[1].at.y))
	wf._floats.clear()


func _test_brackets(m: Node) -> void:
	# U4: the hover cell is marked by four 2 px corner brackets.
	var v = m.view
	check(v.has_method("bracket_rects"), "grid_view has the corner-bracket drawing helper")
	if not v.has_method("bracket_rects"):
		return
	var rs: Array = v.bracket_rects(Rect2(16, 16, 16, 16))
	check(rs.size() == 8, "four corners of two 2 px bars each (%d)" % rs.size())
	var corners := {}
	for r in rs:
		var rr: Rect2 = r
		check(rr.size.x == 2.0 or rr.size.y == 2.0, "every bracket bar is 2 px")
		check(rr.size.x <= 2.0 and rr.size.y <= 2.0, "a bracket bar is at most 2 x 2 px")
	for r in rs:
		var rr: Rect2 = r
		corners[Vector2i(roundi(rr.position.x), roundi(rr.position.y))] = true
	check(corners.size() >= 4, "the bars sit on the four corners")
	# U4: the desktop cursor is a small palette arrow (outline + white only).
	var LifeScript = lf_script
	var cur: Texture2D = LifeScript.cursor_texture()
	check(cur != null and cur.get_width() == 5 and cur.get_height() == 7, "the cursor is a 5 x 7 palette arrow")
	if cur != null:
		var img: Image = cur.get_image()
		var ok_col := true
		var opaque := 0
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				if c.a <= 0.0:
					continue
				opaque += 1
				if not (c.is_equal_approx(Color("1a1420")) or c.is_equal_approx(Color("dedcd6"))):
					ok_col = false
		check(ok_col and opaque > 4, "every cursor pixel is outline or white (%d px)" % opaque)


func _test_stock_count_up(m: Node) -> void:
	var sb = m.stock_label
	var eco: Economy = m.economy
	if sb == null:
		check(false, "the stock bar is built")
		return
	eco.resources.stock["wood"] = 100.0
	sb.refresh(eco)
	sb._process(0.5)
	var label: Label = sb.amount_label("wood")
	check(label != null and label.text == "100", "stock number settles on the real value (%s)" % (label.text if label != null else "?"))
	eco.resources.stock["wood"] = 160.0
	sb.refresh(eco)
	check(sb.text == eco.stock_text(), "stock_bar.text is the real stock at once (%s)" % sb.text)
	if Look.motion() and label != null:
		check(label.text != "160", "the shown number rolls instead of jumping (%s)" % label.text)
		for i in 2:
			sb._process(0.05)
		check(label.text != "160" and label.text != "100", "mid-roll: an in-between number (%s)" % label.text)
		sb._process(0.3)
		check(label.text == "160", "after 0.18 s the roll lands on 160 (%s)" % label.text)
	else:
		check(label != null and label.text == "160", "Reduce motion: final number at once")
	Look.reduce_motion = true
	eco.resources.stock["wood"] = 80.0
	sb.refresh(eco)
	check(label != null and label.text == "80", "Reduce motion: final text at once (%s)" % (label.text if label != null else "?"))
	Look.reduce_motion = false


func _test_tap_ring(m: Node) -> void:
	var tr = m.get("tap_ring")
	check(tr != null, "main has a tap ring node")
	if tr == null:
		return
	tr.clear()
	tr.tap(Vector2(100, 120))
	check(tr.rings_now().size() == 1, "a tap starts one ring")
	Look.effects = false
	tr.clear()
	tr.tap(Vector2(100, 120))
	check(tr.rings_now().is_empty(), "Effects off: no tap ring")
	Look.effects = true
	Look.reduce_motion = true
	tr.clear()
	tr.tap(Vector2(100, 120))
	check(tr.rings_now().is_empty(), "Reduce motion: no expanding ring")
	Look.reset()
	tr.clear()


func _test_refuge(m: Node) -> void:
	# The town is the refuge: more window glow and chimney smoke inside the
	# player's walls at night than outside (glow sprites only, never real lights).
	var dn = m.day_night
	var idf = m.get("idle_fx")
	if dn == null:
		check(false, "day_night is built")
		return
	# Back to the Keep's real reach so places far away are outside the walls.
	m.territory.bonus = 0.0
	m.territory._dirty = true
	var outside_at := Vector2i(-1, -1)
	var outside_checked := false
	for y in range(52, 62):
		for x in range(36, 46):
			var cell := Vector2i(x, y)
			var ht: Dictionary = m.catalog.get_type("house")
			if m.model.can_place(cell, Vector2i(ht.size)) and not m.territory.is_inside(cell + Vector2i(1, 1)):
				outside_checked = not m.territory.is_inside(cell)
				var id: int = m.model.place("house", cell, Vector2i(ht.size))
				if id != GridModel.NO_BUILDING:
					outside_at = cell
					break
		if outside_at != Vector2i(-1, -1):
			break
	check(outside_at != Vector2i(-1, -1), "an outside House stands at %s" % str(outside_at))
	if outside_at == Vector2i(-1, -1):
		return
	check(outside_checked, "the far House was placed outside the walls")
	check(m.territory.is_inside(KEEP_AT), "the Keep's ground is inside the walls")
	_set_parts(m, NIGHT)
	var glow_in: float = dn.refuge_glow_boost(true)
	var glow_out: float = dn.refuge_glow_boost(false)
	check(glow_in > glow_out and glow_out > 0.0, "inside the walls windows glow more (%.2f > %.2f)" % [glow_in, glow_out])
	var spots: Array = dn.windows_of()
	var inside: Array = dn.windows_inside()
	check(spots.size() == inside.size() and spots.size() > 0, "every window pane knows whether it is inside the walls (%d/%d)" % [spots.size(), inside.size()])
	var any_in := inside.has(true)
	var any_out := inside.has(false)
	check(any_in and any_out, "the town has lit windows inside and outside the walls")
	if idf != null:
		idf.set_time(2.0)
		var in_n: int = idf.smoke_weight(outside_at, true)
		var out_n: int = idf.smoke_weight(outside_at, false)
		check(in_n > out_n, "inside the walls the chimney smokes more at night (%d > %d)" % [in_n, out_n])
		_set_parts(m, DAY)
		check(idf.smoke_weight(outside_at, true) == idf.smoke_weight(outside_at, false),
			"by day the chimney smokes the same inside and outside")
		_set_parts(m, NIGHT)
	# The window glow stays glow sprites, never real lights.
	for s in dn.glows.sources:
		if bool(s.get("hand", false)) or str(s.get("kind", "")) == "window":
			if str(s.get("kind", "")) == "window":
				check(not bool(s.get("real_ok", true)), "window glows are never real-light candidates")
				break
