extends "res://tests/test_base.gd"
## Wind and a living floor (ALIVE stage 4): the morning breeze, trees that
## sway, and a floor per biome, all from scripts/ambience.gd with its numbers in
## data/ambience.json.
##  - The breeze: the day phase runs 7 a.m. to 7 p.m. at 30 s an hour, so 8 a.m.
##    is 30 s into the day. It follows the day / night clock while that look
##    runs, else its own timer; it stops while paused, follows Engine.time_scale
##    and freezes with grid_view.animate = false.
##  - About ten leaves (snow on tundra, embers on volcanic) drift across the
##    view from one side for the breeze, in whole pixels, under the units.
##  - Every tree chunk carries the sway shader (tops move, whole pixels), a
##    little more in the breeze.
##  - Meadow: grass tufts (about 1 tile in 12) that bend as the breeze's waves
##    pass. Tundra: ice glints, one at a time, only on ice. Volcanic: the lava
##    and the glowing cracks pulse (a shader on the ground and the lava).
##  - One Settings toggle "Ambience" (ON by default); off in every -s script;
##    off = no material, no particle, no floor: the world exactly as before.
##   godot --headless --path . -s res://tests/test_ambience.gd

const DayNightScript := preload("res://scripts/day_night.gd")
const Village := preload("res://scripts/village.gd")
const TreesScript := preload("res://scripts/trees.gd")
const DATA := "res://data/ambience.json"
const PATH := "user://test_ambience.cfg"

var main: Node
var Amb = null


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	var data = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	check(data is Dictionary, "data/ambience.json reads")
	Amb = load("res://scripts/ambience.gd") if ResourceLoader.exists("res://scripts/ambience.gd") else null
	check(Amb != null, "scripts/ambience.gd exists")
	if not (data is Dictionary) or Amb == null:
		finish("ambience tests")
		return
	_test_data(data)
	_test_art(data)
	_test_settings_store()

	# --- A -s script: off, the world exactly as before ----------------------
	Village.forced = 1
	TreesScript.forced = 1
	main = await new_main()
	check(main.get("ambience") != null, "main has an ambience node")
	check(not main.ambience.enabled, "a -s script: the ambience is off")
	_check_off("a -s script")
	main.queue_free()
	await frames(2)

	# --- Forced on (the real game), meadow, the day / night clock on --------
	Amb.forced = 1
	DayNightScript.forced = 1
	MapCatalog.pending_new = "meadow"
	main = await new_main()
	_prep()
	var amb = main.ambience
	check(amb.enabled, "forced on: the ambience is enabled")
	check(amb.biome_kind() == "leaf", "meadow: leaves (%s)" % amb.biome_kind())
	_test_schedule(data)
	await _test_running()
	await _test_pause_and_freeze()
	await _test_particles(data)
	_test_sway(data)
	await _test_tufts(data)
	await _test_toggle()
	_test_layers()
	main.queue_free()
	await frames(2)

	# --- Tundra: snow and glints only on ice --------------------------------
	MapCatalog.pending_new = "glacier_teeth"
	main = await new_main()
	_prep()
	await _test_tundra(data)
	main.queue_free()
	await frames(2)

	# --- Volcanic: embers and the pulse ---------------------------------------
	MapCatalog.pending_new = "ashfall_caldera"
	main = await new_main()
	_prep()
	await _test_volcanic()
	main.queue_free()
	await frames(2)

	MapCatalog.pending_new = ""
	Amb.forced = -1
	DayNightScript.forced = -1
	TreesScript.forced = -1
	Village.forced = -1
	Engine.time_scale = 1.0
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("ambience tests")


func _prep() -> void:
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.camera.set_cam(Vector2i(16, 32) * 16)


func _test_data(d: Dictionary) -> void:
	print("the numbers")
	var clock: Dictionary = d.get("clock", {})
	check(int(clock.get("day_start_hour", 0)) == 7 and int(clock.get("seconds_per_hour", 0)) == 30,
		"the day starts at 7 a.m., 30 s an hour")
	var breeze: Dictionary = d.get("breeze", {})
	check(int(breeze.get("hour", 0)) == 8, "the breeze comes at 8 a.m.")
	var secs := float(breeze.get("seconds", 0))
	check(secs >= 20.0 and secs <= 30.0, "it blows for 20-30 s (%.0f)" % secs)
	check(int(breeze.get("max_particles", 99)) <= 10, "at most ten leaves (%d)" % int(breeze.get("max_particles", 99)))


func _test_art(d: Dictionary) -> void:
	print("the art: every particle, tuft and glint frame exists (tools/make_sprites.py)")
	var missing := []
	for kind in ["leaf", "snow", "ember"]:
		for f in int(d.particles[kind].frames):
			var p := "res://assets/sprites/fx/%s_%d.png" % [kind, f]
			if not ResourceLoader.exists(p):
				missing.append(p)
	for f in int(d.tufts.frames):
		if not ResourceLoader.exists("res://assets/sprites/terrain/tuft_%d.png" % f):
			missing.append("tuft_%d" % f)
	for f in 2:
		if not ResourceLoader.exists("res://assets/sprites/fx/glint_%d.png" % f):
			missing.append("glint_%d" % f)
	check(missing.is_empty(), "every frame is there and imported %s" % str(missing))


func _test_settings_store() -> void:
	print("Settings > Ambience: ON by default, saved")
	var s := SettingsStore.new(PATH)
	check(s.ambience == true, "ON by default")
	s.ambience = false
	s.save()
	var r := SettingsStore.new(PATH)
	r.load_file()
	check(r.ambience == false, "saved and read back (display/ambience)")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


## Nothing of the ambience shows: no material on the trees or the ground, no
## particle, no floor node drawing.
func _check_off(why: String) -> void:
	var amb = main.ambience
	var bad := []
	if main.town.trees != null:
		for ch in main.town.trees.get_children():
			if ch is CanvasItem and ch.material != null:
				bad.append("tree chunk material")
				break
	for ch in main.view.terrain.get_children():
		if ch is CanvasItem and ch.material != null:
			bad.append("terrain chunk material")
			break
	if not amb.particles_now().is_empty():
		bad.append("particles")
	if amb.air != null and amb.air.visible:
		bad.append("air drawn")
	if amb.floor_root != null and amb.floor_root.visible:
		bad.append("floor drawn")
	check(bad.is_empty(), "%s: no material, no particle, no floor %s" % [why, str(bad)])


func _test_schedule(d: Dictionary) -> void:
	print("the breeze at 8 a.m.: 30 s into the day, on the day / night clock")
	var amb = main.ambience
	var dn = main.day_night
	var secs := float(d.breeze.seconds)
	check(dn.enabled, "(set-up) the day / night look runs")
	check(is_equal_approx(amb.breeze_start(), 30.0), "8 a.m. = 30 s into the cycle (%.1f)" % amb.breeze_start())
	var cases := [[0.0, false], [29.9, false], [30.0, true], [30.0 + secs * 0.5, true],
		[30.0 + secs - 0.05, true], [30.0 + secs + 0.05, false], [200.0, false], [629.9, false],
		[630.0, true]]
	var bad := []
	for c in cases:
		amb.set_clock(float(c[0]))
		if amb.in_breeze() != bool(c[1]):
			bad.append(c[0])
	check(bad.is_empty(), "blows from 30 s to %.0f s, every morning, and not otherwise %s" % [30.0 + secs, str(bad)])
	amb.set_clock(31.0)
	check(is_equal_approx(dn.time, 31.0) and is_equal_approx(amb.clock(), 31.0),
		"with the look on, the breeze reads the day / night clock")
	main.set_day_night(false)
	check(not dn.enabled, "(set-up) the look off")
	amb.set_clock(31.0)
	check(amb.in_breeze() and is_equal_approx(amb.clock(), 31.0), "with the look off, its own clock (31 s: blowing)")
	amb.set_clock(29.0)
	check(not amb.in_breeze(), "its own clock: 29 s, not yet")
	main.set_day_night(true)


## Game seconds the ambience clock moved in `scale` x real time.
func _measure(scale: float) -> Vector2:
	Engine.time_scale = scale
	var amb = main.ambience
	await frames(3)
	amb.set_clock(100.0)
	var t0 := Time.get_ticks_usec()
	var elapsed := 0.0
	while elapsed < 0.4:
		await process_frame
		elapsed = float(Time.get_ticks_usec() - t0) / 1000000.0
	return Vector2(amb.clock() - 100.0, elapsed)


func _test_running() -> void:
	print("its own clock follows the game speed")
	main.set_day_night(false)
	var one: Vector2 = await _measure(1.0)
	var twice: Vector2 = await _measure(2.0)
	Engine.time_scale = 1.0
	check(one.x > 0.2, "its own clock ran (%.2f s)" % one.x)
	check(absf(one.x / one.y - 1.0) < 0.15, "x1: as fast as real time (%.2f / %.2f)" % [one.x, one.y])
	check(absf(twice.x / twice.y - 2.0) < 0.2, "x2: twice as fast (%.2f in %.2f)" % [twice.x, twice.y])
	main.set_day_night(true)


func _test_pause_and_freeze() -> void:
	print("pause and animate = false stop it")
	var amb = main.ambience
	main.set_day_night(false)
	amb.set_clock(40.0)
	var t0: float = amb.time
	main.get_tree().paused = true
	await frames(10)
	check(is_equal_approx(amb.clock(), 40.0) and is_equal_approx(amb.time, t0), "paused: nothing moves")
	main.get_tree().paused = false
	await frames(5)
	check(amb.clock() > 40.0, "unpaused: it runs again")
	main.view.animate = false
	amb.set_clock(40.0)
	var before: Array = amb.particles_now()
	var t1: float = amb.time
	await frames(10)
	check(is_equal_approx(amb.time, t1) and amb.particles_now() == before, "animate = false: frozen")
	main.view.animate = true
	main.set_day_night(true)


func _test_particles(d: Dictionary) -> void:
	print("about ten leaves drift across the view from one side, whole pixels")
	var amb = main.ambience
	var most := int(d.breeze.max_particles)
	var secs := float(d.breeze.seconds)
	var view: Rect2 = amb.view_rect()
	var counts := []
	var bad_px := 0
	var outside := 0
	var wrong_way := 0
	var t := 0.0
	while t < secs:
		amb.set_clock(30.0 + t)
		var now: Array = amb.particles_now()
		counts.append(now.size())
		for p in now:
			var at: Vector2 = p.at
			if at != at.round():
				bad_px += 1
			if not view.grow(8.0).has_point(at):
				outside += 1
		amb.set_clock(30.0 + t + 0.5)
		var later: Array = amb.particles_now()
		for p in now:
			for q in later:
				if int(q.id) == int(p.id) and float(q.at.x) < float(p.at.x):
					wrong_way += 1
		t += 0.5
	check(counts.max() >= 6 and counts.max() <= most, "up to %d at once (most %d)" % [most, counts.max()])
	check(bad_px == 0, "every particle on a whole pixel (%d not)" % bad_px)
	check(outside == 0, "every particle inside the view (%d outside)" % outside)
	check(wrong_way == 0, "all drift the same way, from one side (%d back)" % wrong_way)
	amb.set_clock(30.0 + secs + 1.0)
	check(amb.particles_now().is_empty(), "after the breeze: none")
	amb.set_clock(10.0)
	check(amb.particles_now().is_empty(), "before it: none")
	# Drawn: the air node redraws with them, and draws nothing out of the breeze.
	amb.set_clock(36.0)
	check(amb.air != null and amb.air.visible, "the air node shows in the breeze")


func _test_sway(d: Dictionary) -> void:
	print("trees sway: every chunk carries the sway shader, more in the breeze")
	var amb = main.ambience
	var trees = main.town.trees
	check(trees != null and trees.chunk_count() > 0, "(set-up) trees")
	var missing := 0
	for ch in trees.get_children():
		if ch is CanvasItem and ch.material != amb.sway_material:
			missing += 1
	check(missing == 0, "every tree chunk has the sway material (%d without)" % missing)
	var src: String = amb.sway_material.shader.code
	check(src.contains("round("), "the shader moves the tops in whole pixels")
	amb.set_clock(200.0)
	var calm: float = float(amb.sway_material.get_shader_parameter("amp"))
	amb.set_clock(36.0)
	var windy: float = float(amb.sway_material.get_shader_parameter("amp"))
	check(calm >= 1.0 and windy > calm and windy <= 3.0,
		"1 px at rest, a little more in the breeze (%.1f -> %.1f)" % [calm, windy])
	# A tree planted in a new chunk gets the material too.
	var made: Node = trees._chunk_for(Vector2i(2, 62), true)
	check(made != null and made.material == amb.sway_material, "a new chunk gets the material")


func _test_tufts(d: Dictionary) -> void:
	print("meadow: grass tufts, about 1 tile in 12, that bend as the waves pass")
	var amb = main.ambience
	var tufts: Array = amb.tuft_tiles()
	var grass := 0
	var b: Rect2i = main.model.bounds
	for y in range(b.position.y, b.end.y):
		for x in range(b.position.x, b.end.x):
			if main.model.terrain_at(Vector2i(x, y)) == "":
				grass += 1
	var share := float(tufts.size()) / maxf(float(grass), 1.0)
	check(share > 1.0 / 20.0 and share < 1.0 / 8.0, "about 1 grass tile in 12 (%d of %d)" % [tufts.size(), grass])
	var off_grass := 0
	for c in tufts:
		if main.model.terrain_at(c) != "":
			off_grass += 1
	check(off_grass == 0, "only on grass (%d not)" % off_grass)
	var big := 0
	for ch in amb.floor_root.get_children():
		if ch.rect.size.x > 16 or ch.rect.size.y > 16:
			big += 1
	check(amb.floor_root.get_child_count() > 1 and big == 0, "drawn in chunks of 16 x 16 tiles (culled off screen)")
	amb.set_clock(200.0)
	var bent := 0
	for c in tufts:
		bent += amb.tuft_frame(c)
	check(bent == 0, "out of the breeze: every tuft stands")
	var seen := 0
	var t := 0.0
	while t < float(d.breeze.seconds):
		amb.set_clock(30.0 + t)
		for c in tufts:
			if amb.tuft_frame(c) > 0:
				seen += 1
		t += 1.0
	check(seen > 0, "in the breeze the waves bend tufts (%d bends seen)" % seen)
	check(amb.floor_root.visible, "the floor shows")


func _test_toggle() -> void:
	print("Settings > Ambience: off = exactly as before, on again = back")
	var amb = main.ambience
	check(main.menu.get("ambience_button") != null, "the pause menu has an Ambience row")
	if main.menu.get("ambience_button") != null:
		check(main.menu.ambience_button.text == "On", "it reads On")
		main.menu.press_ambience()
		check(not amb.enabled and not main.settings.ambience, "pressing it turns the ambience off")
		amb.set_clock(36.0)
		_check_off("toggled off")
		main.menu.press_ambience()
		check(amb.enabled and main.settings.ambience, "pressing again turns it on")
		amb.set_clock(36.0)
		check(not amb.particles_now().is_empty() and main.town.trees.get_child(0).material == amb.sway_material,
			"leaves and sway come back")
	main.set_ambience(false)
	check(not amb.enabled, "main.set_ambience(false)")
	main.set_ambience(true)
	check(amb.enabled, "main.set_ambience(true)")


func _test_layers() -> void:
	print("under the units and the UI")
	var amb = main.ambience
	var army: Node = main.army
	check(amb.air.get_parent() == army.get_parent() and amb.air.get_index() < army.get_index(),
		"the air is drawn before the army (under the units)")
	var p: Node = amb.air
	var on_layer := false
	while p != null:
		if p is CanvasLayer:
			on_layer = true
		p = p.get_parent()
	check(not on_layer, "the air is in the world, not on a UI layer")
	check(amb.floor_root.get_parent() == main.view.terrain, "the floor is part of the ground (under the buildings)")


func _test_tundra(d: Dictionary) -> void:
	print("tundra: snow, and glints only on ice")
	var amb = main.ambience
	check(amb.biome_kind() == "snow", "tundra: snow (%s)" % amb.biome_kind())
	amb.set_clock(36.0)
	var flakes: Array = amb.particles_now()
	check(not flakes.is_empty() and str(flakes[0].kind) == "snow", "snow drifts in the breeze")
	check(amb.tuft_tiles().is_empty(), "no grass tufts on the tundra")
	var seen := {}
	var off_ice := 0
	var t := 0.0
	while t < 30.0:
		amb.time = t
		for g in amb.glints_now():
			seen[g.tile] = true
			if main.model.terrain_at(g.tile) != "water":
				off_ice += 1
		t += 0.25
	check(seen.size() >= 3, "glints come and go (%d tiles in 30 s)" % seen.size())
	check(off_ice == 0, "only on ice (%d not)" % off_ice)
	amb.time = 5.0
	check(amb.glints_now().size() <= 1, "one at a time")


func _test_volcanic() -> void:
	print("volcanic: embers, and the lava and cracks pulse")
	var amb = main.ambience
	check(amb.biome_kind() == "ember", "volcanic: embers (%s)" % amb.biome_kind())
	amb.set_clock(36.0)
	var embers: Array = amb.particles_now()
	check(not embers.is_empty() and str(embers[0].kind) == "ember", "embers drift in the breeze")
	check(amb.pulse_material != null, "a pulse material")
	var bare := 0
	var layers := 0
	for ch in main.view.terrain.get_children():
		if not (ch is CanvasItem) or ch == amb.floor_root:
			continue
		if ch.material != amb.pulse_material:
			bare += 1
		for w in ch.get_children():
			layers += 1
			if w.material != amb.pulse_material:
				bare += 1
	check(bare == 0 and layers > 0, "every ground chunk and lava layer pulses (%d without, %d lava layers)" % [bare, layers])
	var src: String = amb.pulse_material.shader.code
	check(src.contains("8a2e30") or src.contains("0x8a"), "the pulse steps palette colours (red1 named)")
	var t0 = amb.pulse_material.get_shader_parameter("t")
	await frames(5)
	check(float(amb.pulse_material.get_shader_parameter("t")) > float(t0), "the pulse moves with time")
	main.set_ambience(false)
	check(main.view.terrain.get_child(0).material == null, "off: the ground has no material")
	main.set_ambience(true)
