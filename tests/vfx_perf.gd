extends "res://tests/test_base.gd"
## The action effects under a real fight (polish D2): 20 soldiers against 20
## raiders on meadow at night, 240 frames, the effects on and then off (the
## same fight, topped back up to 20 v 20 every frame so both passes fight the
## same size crowd). Needs a REAL window (not --headless):
##   godot --path . -s res://tests/vfx_perf.gd
## Prints one line per pass: frame mean, p95, draw calls, primitives and the
## average number of live particles.

const DayNightScript := preload("res://scripts/day_night.gd")
const FRAMES := 240

var main: Node
var centre := Vector2i.ZERO


func _initialize() -> void:
	SettingsStore.default_path = "user://vfx_perf.cfg"
	DayNightScript.forced = 1
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	main = await new_main()
	main.caves.set_process(false)
	main.raids.set_process(false)
	var st: Array = main.map_data.get("start_camera_tile", [24, 40])
	centre = Vector2i(int(st[0]), int(st[1]) + 1)
	main.army.animate = true
	if main.day_night != null and main.day_night.enabled:
		main.day_night.load_time(480.0)   # the middle of the night
	main.camera.set_zoom_index(0)         # the widest view: the whole fight on screen
	main.camera.jump_to(Vector2(centre) * 16.0)
	await frames(10)
	Look.effects = true
	await measure_pass("ON", true)
	Look.effects = false
	main.vfx.clear()
	await measure_pass("OFF", false)
	Look.reset()
	main.queue_free()
	await frames(3)
	DayNightScript.forced = -1
	finish("vfx perf probe")


## Keep the field at 20 soldiers v 20 raiders, all fighting.
func top_up() -> void:
	var mine := 0
	var foes := 0
	for u in main.army.units:
		if u.side == "player":
			mine += 1
		elif u.side == "enemy" and u.has("raid_test"):
			foes += 1
	var need := []
	for i in maxi(0, 20 - mine):
		need.append("melee" if i % 3 != 2 else "ranged")
	for i in maxi(0, 20 - foes):
		need.append("orc" if i % 3 != 2 else "orc_archer")
	if need.is_empty():
		return
	var tiles: Array = main.army.free_tiles_near(centre, need.size(), [], null, 600, true)
	var k := 0
	for kind in need:
		if k >= tiles.size():
			break
		# A raider carries "raid_test" so this probe can count its own enemy crowd
		# apart from the cave's zombies that were already on the map.
		var extra := {"raid_test": true} if str(kind).begins_with("orc") else {}
		var u: Dictionary = main.army.spawn(str(kind), tiles[k], extra)
		k += 1
	# Everyone attacks the nearest foe of the other side.
	for u in main.army.units:
		var foe := nearest_foe(u)
		if not foe.is_empty():
			u["order"] = "attack"
			u["target"] = foe.uid


func nearest_foe(u: Dictionary) -> Dictionary:
	var best := {}
	var best_d := 1e9
	for o in main.army.units:
		if o.side == u.side or o.get("static", false):
			continue
		if u.side == "player" and not o.has("raid_test") and not o.has("raid"):
			continue
		if u.side == "enemy" and o.side != "player":
			continue
		var d: float = Vector2(u.pos).distance_to(Vector2(o.pos))
		if d < best_d:
			best_d = d
			best = o
	return best


func measure_pass(label: String, on: bool) -> void:
	for i in 30:
		top_up()
		await process_frame
	var gaps := []
	var calls := 0.0
	var prims := 0.0
	var live := 0.0
	var hits := 0.0
	var last := Time.get_ticks_usec()
	for i in FRAMES:
		top_up()
		await process_frame
		var now := Time.get_ticks_usec()
		gaps.append((now - last) / 1000.0)
		last = now
		calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		live += main.vfx.live
		hits += main.army.projectiles.size()
	gaps.sort()
	var sum := 0.0
	for g in gaps:
		sum += g
	print("VFX %s  units %d | frame mean %.2f ms  p95 %.2f  max %.2f | draw calls %.0f  primitives %.0f | live particles %.1f  arrows %.1f" % [
		label, main.army.units.size(), sum / gaps.size(), gaps[int(gaps.size() * 0.95)], gaps[-1],
		calls / FRAMES, prims / FRAMES, live / FRAMES, hits / FRAMES])
	print("   (effects %s, %d frames, night, meadow, zoom 0.5x)" % ["on" if on else "off", FRAMES])
