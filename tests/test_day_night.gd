extends "res://tests/test_base.gd"
## Day and night, stage D1 (scripts/day_night.gd, data/day_night.json and the
## screen shader assets/shaders/day_night.gdshader). Only the LOOK changes: no
## rule or timer reads the clock.
## Run: godot --headless --path . -s res://tests/test_day_night.gd
## Covers: off in a -s script unless forced (no layer made at all), the 600 s
## cycle and its four phases, the values at each phase's middle and halfway
## between two middles, Engine.time_scale and pause, the Settings switch (ON by
## default, saved in settings.cfg), the layer order (over the world, under every
## UI layer), the lights (listed types, finished buildings only, culled to the
## screen, at most max_lights, whole screen pixels), the house windows, the
## save's optional "day_time" key (SaveGame.VERSION unchanged), and a dungeon
## view hiding the look.

const DayNightScript := preload("res://scripts/day_night.gd")
const Village := preload("res://scripts/village.gd")
const DATA := "res://data/day_night.json"
const PATH := "user://test_day_night.cfg"
const FILE := "user://test_day_night_save.json"

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = PATH
	_cleanup()
	var data = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	check(data is Dictionary, "data/day_night.json reads")

	# --- Off in a -s script unless forced -----------------------------------
	print("a -s script: off")
	Village.forced = 0
	check(DayNightScript.forced == -1 and not DayNightScript.on(), "forced -1 in a -s script: off")
	main = await new_main()
	check(main.day_night != null and not main.day_night.enabled, "off: the look is not enabled")
	check(main.day_night.layer == null and main.day_night.overlay_layer == null,
		"off: no layer is made at all")
	check(main.army.bars_in_draw, "off: the HP bars stay in the army's own draw")
	check(not main.collect_state().has("day_time"), "off: nothing about the day goes into a save")
	main.queue_free()
	await frames(2)

	# --- Forced on (the real game) ------------------------------------------
	DayNightScript.forced = 1
	Village.forced = 1     # the real game's mode: the quest panel must stay untinted
	main = await new_main()
	_prep(main)
	check(main.day_night.enabled, "forced on: the look is enabled")
	check(main.day_night.time < 1.0, "a new game starts at the start of the day (%.3f)" % main.day_night.time)
	_test_data(data)
	_test_clock()
	_test_values(data)
	_test_layers()
	_test_lights()
	await _test_running()
	await _test_switch()
	await _test_save()
	await _test_dungeon()
	main.queue_free()
	await frames(2)
	_cleanup()
	DayNightScript.forced = -1
	Village.forced = -1
	Engine.time_scale = 1.0
	finish("day and night tests")


func _cleanup() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	for slot in [SaveGame.MANUAL, SaveGame.AUTO]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.path_for(slot)))


## The headless main keeps its own clock off the test's timings.
func _prep(city: Node) -> void:
	city.set_process(false)
	city.army.animate = false
	city.caves.set_process(false)
	city.raids.set_process(false)
	city.research.set_process(false)
	city.dungeons.set_process(false)


# --- The data and the clock --------------------------------------------------

func _test_data(data: Dictionary) -> void:
	print("data/day_night.json")
	var dn = main.day_night
	check(dn.cycle() == 600.0, "a 600 s cycle (%d)" % int(dn.cycle()))
	check(dn.cycle() == float(data.cycle), "the cycle is the data's")
	var total := 0.0
	var ids := []
	for p in data.phases:
		total += float(p.seconds)
		ids.append(str(p.id))
	check(absf(total - 600.0) < 0.001, "the four phases fill the cycle (%d s)" % int(total))
	check(ids == ["day", "dusk", "night", "dawn"], "day, dusk, night, dawn in that order %s" % [ids])
	check(int(data.get("max_lights", 0)) == 64, "max_lights is 64")
	for id in ["keep", "house", "manor", "watchtower", "barracks", "archery_range"]:
		check(data.get("lights", {}).has(id), "%s carries a light" % id)
	check(not data.get("lights", {}).has("site"), "a site is not in the light table")


func _test_clock() -> void:
	print("the clock and the phases")
	var dn = main.day_night
	var want := {0.0: "day", 359.0: "day", 360.0: "dusk", 420.0: "night",
		539.0: "night", 540.0: "dawn", 599.0: "dawn", 600.0: "day"}
	for t in want:
		check(dn.phase_at(t) == want[t], "%d s is %s (%s)" % [int(t), want[t], dn.phase_at(t)])
	dn.time = 599.9
	dn.advance(0.2)
	check(absf(dn.time - 0.1) < 0.0001, "the clock wraps to the next day (%.3f)" % dn.time)
	dn.advance(-0.3)
	check(dn.time >= 0.0 and dn.time < 600.0, "a negative step wraps the other way too (%.3f)" % dn.time)
	dn.load_time(0.0)
	dn.load_time(1234.5)
	check(dn.phase_at(dn.time) == dn.phase_at(1234.5), "a loaded time is wrapped into the cycle (%.3f)" % dn.time)
	dn.load_time(0.0)


func _test_values(data: Dictionary) -> void:
	print("the phase values and the blend")
	var dn = main.day_night
	var at := 0.0
	var mids: Array = []
	var vals: Array = []
	for p in data.phases:
		mids.append(at + float(p.seconds) / 2.0)
		vals.append(p)
		at += float(p.seconds)
	for i in vals.size():
		var p: Dictionary = vals[i]
		var v: Dictionary = dn.values_at(float(mids[i]))
		var t: Array = p.tint
		check(v.tint.is_equal_approx(Color(float(t[0]), float(t[1]), float(t[2]))),
			"%s: the tint at its middle is the data's (%s)" % [p.id, v.tint])
		check(is_equal_approx(float(v.sat), float(p.sat)) and is_equal_approx(float(v.glow), float(p.glow))
			and is_equal_approx(float(v.cap), float(p.cap)) and is_equal_approx(float(v.pool), float(p.pool)),
			"%s: sat %.2f glow %.2f cap %.2f pool %.2f are the data's" %
			[p.id, v.sat, v.glow, v.cap, v.pool])
	# Halfway between two middles: the average of the two phases (the last one
	# wraps through 600 s back to the day).
	for i in vals.size():
		var a: Dictionary = vals[i]
		var b: Dictionary = vals[(i + 1) % vals.size()]
		var m0 := float(mids[i])
		var m1: float = float(mids[(i + 1) % vals.size()])
		if m1 <= m0:
			m1 += 600.0
		var h := fposmod((m0 + m1) / 2.0, 600.0)
		var v: Dictionary = dn.values_at(h)
		check(absf(float(v.sat) - (float(a.sat) + float(b.sat)) / 2.0) < 0.002,
			"halfway %s -> %s: sat is the average (%.2f)" % [a.id, b.id, v.sat])
		check(absf(float(v.pool) - (float(a.pool) + float(b.pool)) / 2.0) < 0.002,
			"halfway %s -> %s: pool is the average (%.2f)" % [a.id, b.id, v.pool])
	# The dusk -> night middle is 30 s into the night span (420 s is the border,
	# not a middle): the blend is smooth across it.
	var dusk: Dictionary = vals[1]
	var night: Dictionary = vals[2]
	var mid_dn: Dictionary = dn.values_at(435.0)
	check(absf(float(mid_dn.cap) - (float(dusk.cap) + float(night.cap)) / 2.0) < 0.002,
		"435 s is the dusk/night average (%.2f)" % mid_dn.cap)
	check(absf(float(dn.values_at(419.9).cap) - float(dn.values_at(420.1).cap)) < 0.01,
		"no jump across the 420 s phase border")
	check(absf(float(dn.values_at(599.9).cap) - float(dn.values_at(0.1).cap)) < 0.01,
		"no jump where the cycle wraps")
	# Night is much lighter than the dungeon's darkest band (0.86 alpha of outline).
	check(float(night.cap) >= 0.8, "the night's brightness cap stays high (%.2f)" % float(night.cap))
	check(float(night.sat) >= 0.4, "the night keeps some colour (sat %.2f)" % float(night.sat))
	# A new game starts at the start of the day (t = 0), which is 30 s past the
	# dawn's middle: a slight afterglow (1/7 of the way from dawn to day), and
	# the day's own values from its middle on.
	var start: Dictionary = dn.values_at(0.0)
	var dawn: Dictionary = vals[3]
	var day0: Dictionary = vals[0]
	check(float(start.pool) > float(day0.pool) and float(start.pool) < float(dawn.pool),
		"the start of the day keeps a little dawn afterglow (pool %.2f)" % start.pool)
	check(absf(float(start.cap) - 1.0) < 0.03, "and is almost the day's brightness (cap %.2f)" % start.cap)
	check(dn.values_at(180.0).tint.is_equal_approx(Color.WHITE), "the middle of the day is untinted")


# --- The layer order ---------------------------------------------------------

func _test_layers() -> void:
	print("the layers")
	var dn = main.day_night
	check(dn.layer.layer == DayNightScript.LAYER and dn.layer.layer == 1,
		"the look is on layer 1 (%d)" % dn.layer.layer)
	check(dn.layer.layer > 0, "over the world canvas (layer 0)")
	check(dn.overlay_layer.layer > dn.layer.layer, "the glows / HP bars draw over the darkness")
	check(dn.overlay_layer.layer < main.ui_layer.layer, "but under the UI layer")
	check(dn.overlay_layer.follow_viewport_enabled, "the overlay follows the camera")
	check(main.ui_layer.layer == main.UI_LAYER and main.ui_layer.layer > dn.overlay_layer.layer,
		"the UI layer is over both (%d)" % main.ui_layer.layer)
	var lowest := 99
	for c in main.get_children():
		if c is CanvasLayer and c != dn.layer and c != dn.overlay_layer and c.layer > 0:
			lowest = mini(lowest, c.layer)
			check(c.layer > dn.layer.layer, "%s (layer %d) draws over the look" % [c.name, c.layer])
	check(lowest == main.ui_layer.layer, "the UI layer is the lowest one above the look (%d)" % lowest)
	check(main.menu.get_parent().layer == 10, "the pause menu keeps layer 10")
	# The UI really lives there: never tinted.
	check(main.toolbar.get_parent() == main.ui_layer, "the toolbar is on the UI layer")
	check(main.hud.get_parent() == main.ui_layer, "the HUD is on the UI layer")
	check(main.stock_label.get_parent() == main.ui_layer, "the stock bar is on the UI layer")
	check(main.ui_layer.is_ancestor_of(main.hud.minimap), "the minimap is on the UI layer")
	check(main.phone_deck.get_parent() == main.ui_layer, "the phone deck is on the UI layer")
	check(main.village != null and main.village.quest_panel != null
		and main.village.quest_panel.get_parent() == main.ui_layer, "the quest panel is on the UI layer")
	# The world's own items are under it.
	check(not main.ui_layer.is_ancestor_of(main.army), "the army is in the world, under the look")
	check(not dn.layer.is_ancestor_of(main.hud), "the HUD is not inside the look's layer")


# --- Lights and windows ------------------------------------------------------

## Places `type_id` on the nearest free ring around the start tile; the tile, or
## Vector2i(-1, -1) when nothing fits.
func _place(type_id: String, size := Vector2i(0, 0)) -> Vector2i:
	var t: Dictionary = main.catalog.get_type(type_id)
	var sz: Vector2i = size if size != Vector2i.ZERO else Vector2i(t.size)
	var c: Array = main.map_data.start_camera_tile
	var centre := Vector2i(int(c[0]), int(c[1]))
	for ring in range(2, 9):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring:
					continue
				var at := centre + Vector2i(dx, dy)
				if main.model.place(type_id, at, sz) != GridModel.NO_BUILDING:
					return at
	return Vector2i(-1, -1)


func _test_lights() -> void:
	print("the lights")
	var dn = main.day_night
	# Big screen, world pixels: everything is "on screen" here.
	var all_screen := Rect2(Vector2(-100000, -100000), Vector2(200000, 200000))
	var keep_at := _place("keep")
	check(keep_at.x >= 0, "a Keep placed at %s" % keep_at)
	var n0: int = dn.lights_on_screen(Transform2D.IDENTITY, all_screen).size()
	check(n0 == 1, "the Keep is the only light so far (%d)" % n0)
	var house_at := _place("house")
	check(house_at.x >= 0, "a House placed at %s" % house_at)
	var n1: int = dn.lights_on_screen(Transform2D.IDENTITY, all_screen).size()
	check(n1 == n0 + 1, "a House adds its light (%d)" % n1)
	# Types with no entry in the data give no light.
	for id in ["farm", "storehouse", "woodcutter", "monument"]:
		if main.catalog.get_type(id).is_empty():
			continue
		var at := _place(id)
		if at.x < 0:
			continue
		check(dn.lights_on_screen(Transform2D.IDENTITY, all_screen).size() == n1,
			"%s has no light in the data" % id)
	# A building site is a "site" and lights nothing (only finished buildings do).
	var site_at := _place("site")
	check(site_at.x >= 0, "a building site placed at %s" % site_at)
	check(dn.lights_on_screen(Transform2D.IDENTITY, all_screen).size() == n1, "a site gives no light")
	for id in ["manor", "watchtower", "barracks", "archery_range"]:
		var at := _place(id)
		check(at.x >= 0, "a %s placed at %s" % [id, at])
	var all: Array = dn.lights_on_screen(Transform2D.IDENTITY, all_screen)
	check(all.size() == 6, "the six listed buildings light up (%d)" % all.size())
	# Culled to the screen: the same buildings on a tiny screen give none.
	check(dn.lights_on_screen(Transform2D.IDENTITY, Rect2(Vector2.ZERO, Vector2(16, 16))).is_empty(),
		"a screen far from every building gets no lights")
	# Culled by the real camera too: only what its pool touches.
	var screen := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var ct: Transform2D = root.get_canvas_transform()
	var on_screen: Array = dn.lights_on_screen(ct, screen)
	check(on_screen.size() >= 1 and on_screen.size() <= all.size(),
		"the camera sees %d of the %d lights" % [on_screen.size(), all.size()])
	# Whole screen pixels: no shimmer while the camera moves.
	var bad := 0
	for l in on_screen:
		if l.x != roundf(l.x) or l.y != roundf(l.y) or l.z != roundf(l.z) or l.z < 1.0:
			bad += 1
	check(bad == 0, "every light is settled in whole screen pixels (%d bad)" % bad)
	# Never more than max_lights.
	var saved: int = int(dn.cfg.max_lights)
	dn.cfg["max_lights"] = 2
	check(dn.lights_on_screen(Transform2D.IDENTITY, all_screen).size() == 2, "capped at max_lights")
	dn.cfg["max_lights"] = 1000
	check(dn.lights_on_screen(Transform2D.IDENTITY, all_screen).size() <= DayNightScript.MAX_LIGHTS,
		"a max_lights above the shader's array is clamped to 64")
	dn.cfg["max_lights"] = saved
	# Keep 30 px centred 8 px down, House 14 px centred 10 px down (in world px).
	var one: Dictionary = {"k": {"type": "keep", "origin": Vector2i(4, 4), "size": Vector2i(4, 4)}}
	var lk: Vector4 = dn.lights_on_screen(Transform2D.IDENTITY, all_screen, one)[0]
	var centre := (Vector2(4, 4) + Vector2(4, 4) / 2.0) * 16.0
	check(is_equal_approx(lk.z, 30.0), "the Keep's pool is 30 px (%d)" % int(lk.z))
	check(is_equal_approx(lk.x, roundf(centre.x)) and is_equal_approx(lk.y, roundf(centre.y + 8.0)),
		"the Keep's light sits at its centre + 8 px down (%s)" % [Vector2(lk.x, lk.y)])
	var hh: Dictionary = {"h": {"type": "house", "origin": Vector2i(4, 4), "size": Vector2i(2, 2)}}
	var lh: Vector4 = dn.lights_on_screen(Transform2D.IDENTITY, all_screen, hh)[0]
	check(is_equal_approx(lh.z, 14.0), "the House's pool is 14 px (%d)" % int(lh.z))
	# A zoomed-out camera gives smaller pools in screen px (the shader's units).
	var zoomed := Transform2D(0.0, Vector2(0.5, 0.5), 0.0, Vector2.ZERO)
	var lz: Vector4 = dn.lights_on_screen(zoomed, all_screen, hh)[0]
	check(is_equal_approx(lz.z, 7.0), "at 0.5x the House's pool is 7 screen px (%d)" % int(lz.z))
	# Windows: two warm panes per House, on the sprite's window pixels. (The
	# Manor placed above has its own four since the polish pass's Stage L.)
	var house_rect := Rect2(Vector2(house_at) * 16.0, Vector2(32, 32))
	var panes: Array = dn.windows_of().filter(func(r): return house_rect.encloses(r))
	check(panes.size() == 2, "one House: two window panes (%d)" % panes.size())
	check(dn.windows_of().size() == 6, "the House's 2 and the Manor's 4 (%d)" % dn.windows_of().size())
	if panes.size() == 2:
		check(panes[0] == Rect2(Vector2(house_at) * 16.0 + Vector2(5, 21), Vector2(3, 4))
			and panes[1] == Rect2(Vector2(house_at) * 16.0 + Vector2(23, 21), Vector2(3, 4)),
			"the panes are at 5-7 / 23-25 x, 21-24 y of the sprite")


# --- The clock in real time --------------------------------------------------

## Game seconds the clock moved in `scale` x real seconds (measured, not fed).
## A couple of frames first: the delta of the frame that follows this test's own
## work would otherwise carry that work's time into `time`.
func _measure(scale: float) -> Vector2:
	Engine.time_scale = scale
	var dn = main.day_night
	await frames(3)
	dn.time = 0.0
	var t0 := Time.get_ticks_usec()
	var elapsed := 0.0
	while elapsed < 0.4:
		await process_frame
		elapsed = float(Time.get_ticks_usec() - t0) / 1000000.0
	return Vector2(dn.time, elapsed)


func _test_running() -> void:
	print("the clock follows the game speed and the pause")
	var dn = main.day_night
	var one: Vector2 = await _measure(1.0)
	var twice: Vector2 = await _measure(2.0)
	Engine.time_scale = 1.0
	check(one.x > 0.2, "the clock ran (%.2f game s)" % one.x)
	check(absf(one.x / one.y - 1.0) < 0.15, "x1: as much game time as real time (%.2f / %.2f)" % [one.x, one.y])
	check(absf(twice.x / twice.y - 2.0) < 0.2,
		"x2: twice as fast in real time (%.2f game s in %.2f s)" % [twice.x, twice.y])
	dn.time = 10.0
	main.get_tree().paused = true
	await frames(10)
	check(is_equal_approx(dn.time, 10.0), "paused: the clock does not move (%.3f)" % dn.time)
	main.get_tree().paused = false
	await frames(5)
	check(dn.time > 10.0, "unpaused: it runs again (%.3f)" % dn.time)


# --- The Settings switch -----------------------------------------------------

func _test_switch() -> void:
	print("Settings > Day and night")
	var dn = main.day_night
	check(SettingsStore.new(PATH).day_night, "a fresh settings file has it ON")
	check(main.settings.day_night and main.menu.day_night_button.text == "On",
		"the switch shows On (%s)" % main.menu.day_night_button.text)
	check(dn.layer.visible and dn.overlay_layer.visible, "on: the layer shows")
	check(not main.army.bars_in_draw, "on: the town's HP bars are drawn above the darkness")
	main.menu.set_day_night(false)
	await frames(1)
	check(not main.settings.day_night and main.menu.day_night_button.text == "Off",
		"one click: Off (%s)" % main.menu.day_night_button.text)
	check(not dn.layer.visible and not dn.overlay_layer.visible, "off: the layer hides")
	check(main.army.bars_in_draw, "off: the HP bars are back in the army's own draw")
	var cfg := ConfigFile.new()
	check(cfg.load(PATH) == OK, "settings.cfg was written")
	check(cfg.get_value("display", "day_night", true) == false, "Off is saved in settings.cfg")
	var s := SettingsStore.new(PATH)
	s.load_file()
	check(s.day_night == false, "a restarted store has the switch Off")
	main.menu.set_day_night(true)
	await frames(1)
	check(dn.layer.visible and not main.army.bars_in_draw, "back on: the layer shows again")
	check(main.settings.day_night, "and is saved back On")


# --- Save and load -----------------------------------------------------------

func _load_quiet(state: Dictionary) -> Node:
	var fresh: Node = await new_main()
	_prep(fresh)
	fresh.apply_save(state)
	return fresh


func _test_save() -> void:
	print("the time of day in a save")
	var dn = main.day_night
	dn.time = 123.0
	var why: String = main.save_game(SaveGame.MANUAL)
	check(why == "", "saved: %s" % why)
	var r: Dictionary = SaveGame.read(SaveGame.path_for(SaveGame.MANUAL))
	check(r.ok, "read back: %s" % r.get("error", ""))
	check(absf(float(r.state.get("day_time", -1.0)) - 123.0) < 0.001,
		"the save holds 123 s (%.2f)" % float(r.state.get("day_time", -1.0)))
	# D1 itself adds no version bump; the version is whatever the latest stage owns.
	# With construction C2 merged that is 16, and a D1-only save still loads.
	check(SaveGame.VERSION == 22, "SaveGame.VERSION is 22 (C2's 16, ALIVE 2's 17, ALIVE 7's 18, the wolf's jobs 19, its orders 20, its levels 21, the weather's game_time 22), day_time needs none")
	# The key is optional: a save without it is valid and starts at the day's beginning.
	var old: Dictionary = r.state.duplicate(true)
	old.erase("day_time")
	check(SaveGame.check_state(old) == "", "a save without day_time still checks")
	var fresh := await _load_quiet(old)
	check(fresh.day_night != null and is_equal_approx(fresh.day_night.time, 0.0),
		"a save without the key starts at the start of the day (%.3f)" % fresh.day_night.time)
	check(not fresh.collect_state().has("day_time") or is_equal_approx(float(fresh.collect_state().day_time), 0.0),
		"and saves 0 back")
	fresh.queue_free()
	await frames(2)
	# A save with it keeps the time of day.
	var fresh2 := await _load_quiet(r.state)
	check(absf(fresh2.day_night.time - 123.0) < 0.001, "the time of day survives the load (%.2f)" % fresh2.day_night.time)
	fresh2.queue_free()
	await frames(2)
	# Junk in the key is refused before anything loads.
	var broken: Dictionary = r.state.duplicate(true)
	broken["day_time"] = "noon"
	check(SaveGame.check_state(broken) == "Save file is broken", "a non-number day_time is refused")
	dn.time = 0.0


# --- A dungeon view ----------------------------------------------------------

func _test_dungeon() -> void:
	print("a dungeon hides the look")
	var dn = main.day_night
	check(dn.layer.visible and dn.overlay_layer.visible, "in the town: the look shows")
	main.dungeons.world("hollow")
	main.dungeons.show_view("hollow")
	await frames(2)
	check(main.dungeons.viewing == "hollow", "viewing the dungeon")
	check(not dn.layer.visible and not dn.overlay_layer.visible, "the dungeon hides the look")
	main.dungeons.show_view("")
	await frames(2)
	check(main.dungeons.viewing == "", "back in the town")
	check(dn.layer.visible and dn.overlay_layer.visible, "the look shows again")
