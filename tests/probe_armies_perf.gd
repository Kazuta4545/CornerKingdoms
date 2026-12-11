extends SceneTree
## A performance probe for armies (NOT a suite: the full gate only runs
## tests/test_*.gd, and this file is named probe_* on purpose).
##   godot --headless --path . -s res://tests/probe_armies_perf.gd
##
## The map is grown twice (a 96 x 104 world, the biggest the land gets), 80
## Shieldmen are spawned in the middle and packed into as many armies of
## Armies.MAX_ARMY as they fill (4 armies of 20 before the 8 x 10 change, 8
## armies of 10 after it), every army gets one move order to the far side of
## the map, and then army.step is timed for 300 ticks at 30 Hz: average,
## worst and total ms, plus how many soldiers were still walking at the end.
## Village mode and trees are on, as in the real game.
## Writes one line starting "PROBE " that PROGRESS.md quotes.

const PATH := "user://probe_armies_perf.cfg"
const SOLDIERS := 80
const TICKS := 300
const Village := preload("res://scripts/village.gd")
const Trees := preload("res://scripts/trees.gd")

var main: Node


func _initialize() -> void:
	_run.call_deferred()


func frames(n: int) -> void:
	for _i in n:
		await process_frame


func _run() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Village.forced = 1
	Trees.forced = 1
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(2)
	main.set_process(false)
	main.army.set_process(false)   # step() is timed by hand below
	main.view.animate = false
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	if main.village:
		main.village.set_process(false)
	main.toolbar.deselect()

	# A grown map: the land the game reaches after two growth steps.
	for k in 2:
		var ok: bool = main.growth.grow_next(false)
		print("growth %d: %s -> %s" % [k + 1, ok, main.model.bounds])
	await frames(2)

	# 80 Shieldmen, standing apart, in the middle of the build area.
	var b: Rect2i = main.model.bounds
	var start := Vector2i((b.position.x + b.end.x) / 2, (b.position.y + b.end.y) / 2)
	var tiles: Array[Vector2i] = main.army.free_tiles_near(start, SOLDIERS, [], null, 4000, true)
	for i in mini(tiles.size(), SOLDIERS):
		main.army.spawn("melee", tiles[i])
	print("spawned %d Shieldmen of %d wanted near %s" % [main.army.soldiers().size(), SOLDIERS, start])

	# As many armies of Armies.MAX_ARMY as the 80 soldiers fill.
	var a: Armies = main.armies
	var spots: Array[Vector2i] = main.army.free_tiles_near(start, a.MAX_ARMIES + 4, [], null, 4000, true)
	var made := 0
	for i in spots.size():
		if a.free_count("melee") <= 0 or a.can_create("melee") != "":
			break
		if a.create("melee", spots[i], a.MAX_ARMY).is_empty():
			break
		made += 1
	print("armies: %d of up to %d, %d soldiers each (max %d), %d free" %
		[a.flags.size(), a.max_armies, a.count_of(int(a.flags[0].id)) if made > 0 else 0,
		 a.MAX_ARMY, a.free_count("melee")])

	# One move order to the far side of the map for every army.
	var far := Vector2i(b.end.x - 6, b.end.y - 8)
	for f in a.flags:
		a.select(int(f.id))
		main.army.order_at(Vector2(far * 16) + Vector2(8, 8))
	a.clear_selection()
	var walking: int = main.army.soldiers().filter(func(u): return not u.path.is_empty()).size()
	print("ordered %d soldiers to %s (%d have a path)" % [main.army.soldiers().size(), far, walking])

	# 300 ticks of army.step, timed one by one.
	var total := 0
	var worst := 0
	var worst_at := 0
	for i in TICKS:
		var t0 := Time.get_ticks_usec()
		main.army.step(1.0 / 30.0)
		var ms := Time.get_ticks_usec() - t0
		total += ms
		if ms > worst:
			worst = ms
			worst_at = i
	var avg := float(total) / float(TICKS) / 1000.0
	var moving: int = main.army.soldiers().filter(func(u): return not u.path.is_empty()).size()
	print("PROBE armies=%d size=%d soldiers=%d ticks=%d avg_ms=%.3f worst_ms=%.3f worst_tick=%d still_walking=%d map=%s" %
		[a.flags.size(), a.MAX_ARMY, main.army.soldiers().size(), TICKS, avg, float(worst) / 1000.0,
		 worst_at, moving, main.model.bounds.size])
	Village.forced = -1
	Trees.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	quit(0)
