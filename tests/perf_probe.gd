extends "res://tests/test_base.gd"
## Where the frame time goes once the map has grown (Jamie, 2026-12-06: "it
## starts to chunder after the first expansion", Firefox). Not a suite: a probe.
## A village with working villagers (the tools/web_perf city, people in the
## jobs), the REAL game loop (Main's _process and every node's), headless, no
## vsync: the gap between frames is the CPU cost of one frame.
##   1. the same city at land 0, 1, 2 (grown by the real trigger): what scales with the land
##   2. at the last level, each processing node switched off in turn: its share
##   godot --headless --path . -s res://tests/perf_probe.gd [-- --levels=2 --city=120 --people=40 --speed=1]
## --night: the day/night look on, from the middle of the night (480 s),
## so the polish pass's lights and glows are measured at their busiest.
## --alive: trees and the wolf on (and, once polish D1 is in, the idle looks),
## so the polish pass's living world is measured too: -- --levels=1 --night --alive
## --lights=full|simple|off: the Lights setting for this run (Dusk B-lights
## budget rows; missing = the game's own default, Auto).
## --ruins: the Dusk ruins on (Ruins.forced = 1) and the camera on the first
## ruin, so their own cost is measured (they stand outside the build area).
## --weather=rain|fog|storm|snow: Dusk C-weather-fx, that kind pinned for the
## whole run (Weather.forced = 1, Weather.pinned = kind), so the cost of the
## heaviest kind (storm at night) is measured.

const Village := preload("res://scripts/village.gd")
const DayNightScript := preload("res://scripts/day_night.gd")
const TreesScript := preload("res://scripts/trees.gd")
const WolfScript := preload("res://scripts/wolf.gd")
const IdleFxScript := preload("res://scripts/idle_fx.gd")
const TorchesScript := preload("res://scripts/torches.gd")
const RuinsScript := preload("res://scripts/ruins.gd")
const FRAMES := 240

var main: Node
var levels := 2
var city := 120
var people := 40
var speed := 1
var last_extra := []
var zoom_i := 1
var map_id := ""
var night := false
var alive := false
var lights_level := ""
var ruins_on := false
var weather_kind := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--night":
			night = true
		if a == "--alive":
			alive = true
		if a == "--ruins":
			ruins_on = true
		var kv := a.trim_prefix("--").split("=")
		if kv.size() == 2:
			match kv[0]:
				"levels": levels = int(kv[1])
				"city": city = int(kv[1])
				"people": people = int(kv[1])
				"speed": speed = int(kv[1])
				"zoom": zoom_i = int(kv[1])
				"map": map_id = kv[1]
				"lights": lights_level = kv[1]
				"weather": weather_kind = kv[1]
	SettingsStore.default_path = "user://perf_probe.cfg"
	# Dusk B-lights: --lights=full|simple|off writes the Lights setting into the
	# probe's own settings file before main reads it; no flag = the default (Auto).
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsStore.default_path))
	if lights_level != "":
		var cfg := SettingsStore.new(SettingsStore.default_path)
		cfg.lights_level = lights_level
		cfg.save()
	Village.forced = 1
	TorchesScript.forced = 1   # Dusk C-torches: the measured night has the torches
	GroundLook.forced = 1      # Dusk C-ground: the measured ground has its extras (scatter, seams, foam, reflections, ring)
	if ruins_on:
		RuinsScript.forced = 1
	if weather_kind != "":
		Weather.forced = 1
		Weather.pinned = weather_kind
	if night:
		DayNightScript.forced = 1
	if alive:
		TreesScript.forced = 1
		WolfScript.forced = 1
		IdleFxScript.forced = 1   # the idle looks are off in -s scripts otherwise
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var rows := []
	for lv in range(0, levels + 1):
		main = await fresh(lv)
		await settle(300)
		var r := await measure()
		rows.append([lv, r])
		print("LEVEL %d  land %s  buildings %d  units %d  trees %d  pool %d | frame mean %.2f ms  p95 %.2f  max %.2f" % [
			lv, str(land().size), main.model.building_ids().size() if main.model.has_method("building_ids") else -1,
			main.army.units.size(), tree_count(), main.economy.jobs.pool, r[0], r[1], r[2]])
		print("   process %.2f ms  draw calls %.0f  primitives %.0f  objects %.0f" % last_extra)
		if lv < levels:
			main.queue_free()
			await frames(3)
	# --- draw calls per layer at the last level ---------------------------------
	var base: Array = rows[-1][1]
	var base_calls: float = last_extra[1]
	var shares := []
	for n in canvas_items(main, 0):
		if not n.visible:
			continue
		n.visible = false
		await measure_short()
		n.visible = true
		shares.append([base_calls - last_extra[1], label(n)])
	shares.sort_custom(func(a, b): return a[0] > b[0])
	print("DRAW CALLS at level %d (base %.0f): calls saved when hidden" % [levels, base_calls])
	for s in shares.slice(0, 25):
		print("  %6.0f  %s" % [s[0], s[1]])
	Village.forced = -1
	TorchesScript.forced = -1
	GroundLook.forced = -1
	RuinsScript.forced = -1
	Weather.reset()
	DayNightScript.forced = -1
	TreesScript.forced = -1
	WolfScript.forced = -1
	IdleFxScript.forced = -1
	finish("perf probe")


func fresh(lv: int) -> Node:
	if map_id != "":
		MapCatalog.pending_new = map_id
	var m: Node = await new_main()
	main = m
	m.set_speed(speed) if m.has_method("set_speed") else null
	m.economy.base_storage = -1.0
	m.economy.update_caps()
	for r in ["food", "wood", "stone", "gold"]:
		m.economy.resources.stock[r] = 99999.0
	m.economy.try_place(m.catalog.get_type("keep"), Vector2i(22, 18))
	for k in lv:
		for c in m.caves.caves.map(func(x): return str(x.id)):
			clear_cave(m, c)
		m.growth.grow_next(false)
		await frames(2)
	build_city(city)
	m.camera.set_zoom_index(zoom_i)
	if ruins_on and m.get("ruins") != null and not m.ruins.ruins.is_empty():
		m.camera.jump_to(Vector2(m.ruins.ruins[0].center) * 16.0)
		print("RUINS %d on the map, camera on %s" % [m.ruins.ruins.size(), str(m.ruins.ruins[0].center)])
	var j = m.economy.jobs
	j.pool = people
	j.auto.set_latch(true)
	if night and m.day_night != null and m.day_night.enabled:
		m.day_night.load_time(480.0)   # the clock runs on: a few seconds over the probe
	return m


func settle(n: int) -> void:
	for i in n:
		await process_frame


## [mean, p95, max] ms between frames over FRAMES frames.
func measure() -> Array:
	var gaps := []
	var last := Time.get_ticks_usec()
	var proc := 0.0
	var calls := 0.0
	var prims := 0.0
	var objs := 0.0
	for i in FRAMES:
		await process_frame
		var now := Time.get_ticks_usec()
		gaps.append((now - last) / 1000.0)
		last = now
		proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		objs += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	last_extra = [proc / FRAMES, calls / FRAMES, prims / FRAMES, objs / FRAMES]
	gaps.sort()
	var sum := 0.0
	for g in gaps:
		sum += g
	return [sum / gaps.size(), gaps[int(gaps.size() * 0.95)], gaps[-1]]


func processing_nodes(n: Node) -> Array:
	var out := []
	for c in n.get_children():
		if c.is_processing() and c.get_script() != null:
			out.append(c)
		out += processing_nodes(c)
	return out


func drawn_layers(m: Node) -> Array:
	var out := []
	for name in ["view", "army", "impacts"]:
		var n = m.get(name)
		if n is CanvasItem:
			out.append(n)
	var t = m.town
	for name in ["terrain_view", "trees_view", "walkers", "carriers", "map_objects"]:
		var n = t.get(name) if t != null else null
		if n is CanvasItem and not out.has(n):
			out.append(n)
	return out


func land() -> Rect2i:
	return main.model.bounds if main.model.get("bounds") != null else Rect2i(0, 0, main.model.width, main.model.height)


func tree_count() -> int:
	var t = main.town.get("trees") if main.town != null else null
	if t == null:
		return -1
	for k in ["trees", "list", "cells"]:
		var v = t.get(k)
		if v is Dictionary or v is Array:
			return v.size()
	return -1


## tools/web_perf/web_perf.gd's city: Houses, Farms, Woodcutters, Roads ring by ring.
func build_city(n: int) -> int:
	main.territory.bonus = 999.0
	main.territory._dirty = true
	var l := land()
	var types := ["house", "farm", "house", "woodcutter", "road", "house"]
	var placed := 0
	var center := Vector2i(23, 19)
	for r in range(3, 200, 3):
		for y in range(center.y - r, center.y + r + 1, 3):
			for x in range(center.x - r, center.x + r + 1, 3):
				if placed >= n:
					break
				if maxi(absi(x - center.x), absi(y - center.y)) != r:
					continue
				var c := Vector2i(x, y)
				if not l.has_point(c):
					continue
				var tp: String = types[placed % types.size()]
				if main.economy.try_place(main.catalog.get_type(tp), c) == "":
					placed += 1
	main.territory.bonus = 0.0
	main.territory._dirty = true
	return placed


func measure_short() -> void:
	for i in 3:
		await process_frame
	var calls := 0.0
	for i in 10:
		await process_frame
		calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	last_extra = [0.0, calls / 10.0, 0.0, 0.0]


func canvas_items(n: Node, depth: int) -> Array:
	var out := []
	if depth > 4:
		return out
	for c in n.get_children():
		if c is CanvasItem:
			out.append(c)
		out += canvas_items(c, depth + 1)
	return out


func label(n: Node) -> String:
	var sc = n.get_script()
	var nm := str(n.name)
	if sc != null:
		nm += " [" + str(sc.resource_path).get_file() + "]"
	var p = n.get_parent()
	if p != null and p != main:
		var ps = p.get_script()
		nm = (str(p.name) + ("[" + str(ps.resource_path).get_file() + "]" if ps else "")) + "/" + nm
	return nm