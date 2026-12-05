extends "res://tests/test_base.gd"
## Growing map balance (growing map chat, step 8): simulated time, real rules,
## village mode (the map grows by itself when every cave of its land is
## cleared; scripts/map_growth.gd). The Keep at the map's start tile; then,
## land by land (the first map = land 0, then the 5 rings it grows by), ONE
## fresh army of 6 (3 Shieldmen + 3 Archers, beside the Keep) clears that
## land's caves, nearest first, walking from cave to cave (it heals out of
## combat as usual); only if it is wiped out does a new army of 6 come (counted).
## When the land's last cave falls, the real trigger grows the land and the
## next land gets its own army. Camps (their guards only patrol here: camps.gd
## does not run) and north raids are not part of it (neutral camps suite,
## north_raid_sim). Soldiers are spawned, not trained: this is about the
## caves of each land, not the economy (balance_sim / map_sim).
## Per land: size, caves, enemy multiplier, waves of its first cave, time to
## clear it (marches + fights) and each cave's time and losses, armies used,
## soldiers lost. That price is the balance read-out; the verdict is about
## the growth itself: PASS = in a played game every cave of every land falls
## to soldiers (LIMIT_LAND is only a safety cap) and the real trigger grows
## the map 5 times, to its 5th size.
## Then the rules' speed: microseconds per tick on land 0 and at the 5th size.
##   godot --headless --path . -s res://tests/grow_sim.gd [-- --map=<id>]

const Village := preload("res://scripts/village.gd")
const DT := 0.1
const LIMIT_LAND := 3600.0
const MARCH_LIMIT := 400.0
const ARMY := ["melee", "melee", "melee", "ranged", "ranged", "ranged"]
const SPEED_TICKS := 600

var main: Node
var t := 0.0
var lost := 0
var keep_tile := Vector2i(22, 18)


## The rules for one step (Main's own processing is off: see new_game()).
func tick() -> void:
	main.economy.tick(DT)
	main.barracks.tick(DT)
	main.caves.tick(DT)
	main.army.step(DT)
	main.building_hp.tick(DT)
	t += DT


## A new game on map `id`. Main's processing is off before it enters the
## tree (as in map_sim), so only tick() moves the rules and every run gives
## the same table; deferred calls (the growth trigger) still run on frames.
func new_game(id: String) -> void:
	MapCatalog.pending_new = id
	main = load("res://scenes/main.tscn").instantiate()
	main.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(main)
	await frames(2)
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.dungeons.set_process(false)
	main.army.unit_died.connect(func(u): if u.side == "player": lost += 1)
	t = 0.0


## 6 fresh soldiers on free tiles beside the Keep.
func new_army() -> Array:
	var out: Array = []
	var tiles: Array = main.army.free_tiles_near(keep_tile + Vector2i(1, 3), ARMY.size(), [], null, 600, true)
	for i in mini(tiles.size(), ARMY.size()):
		out.append(main.army.spawn(ARMY[i], tiles[i]))
	return out


func alive(army: Array) -> Array:
	return army.filter(func(u): return main.army.is_alive(u.uid))


## March `army` to 5 tiles in front of cave `c` (on the side it came from).
func march(army: Array, c: Dictionary) -> void:
	var from := Vector2.ZERO
	for u in army:
		from += u.pos / 16.0
	from /= maxf(army.size(), 1)
	var dir: Vector2 = (from - c.center).normalized() if from.distance_to(c.center) > 0.1 else Vector2.DOWN
	var dest := Vector2i((c.center + dir * 5.0).round())
	main.army.order_move(army, dest)
	var guard := 0.0
	while army.any(func(u): return main.army.is_alive(u.uid) and main.army.is_moving(u)) and guard < MARCH_LIMIT:
		tick()
		guard += DT


## Fight cave `c` until it is cleared or `army` is gone (idle soldiers go for
## the nearest foe within 10 tiles, else the cave's first one).
func fight(army: Array, c: Dictionary, until: float) -> void:
	while not c.cleared and not alive(army).is_empty() and t < until:
		var foes: Array = main.army.enemies().filter(func(o): return o.cave == c.id)
		for u in alive(army):
			if u.order != "idle":
				continue
			var near: Array = main.army.enemies().filter(func(o): return o.pos.distance_to(u.pos) < 160.0)
			near.sort_custom(func(a, b): return a.pos.distance_to(u.pos) < b.pos.distance_to(u.pos))
			var target: Array = near if not near.is_empty() else foes
			if not target.is_empty():
				main.army.order_attack([u], target[0])
		tick()


## Clear every cave of the current land with one army (more only if it is
## wiped out). Returns the row.
func clear_land(k: int) -> Dictionary:
	var land: Rect2i = main.model.bounds
	var todo: Array = main.caves.caves.filter(func(c): return not c.cleared)
	var kc := Vector2(keep_tile) + Vector2(1.5, 1.5)
	todo.sort_custom(func(a, b): return a.center.distance_to(kc) < b.center.distance_to(kc))
	var first: Dictionary = todo[0] if not todo.is_empty() else {}
	var row := {"land": k, "size": land.size, "caves": todo.size(), "mult": float(first.get("mult", 1.0)),
		"waves": str(first.get("waves", [])), "armies": 1, "lost": 0, "ok": false, "note": ""}
	var t0 := t
	var lost0 := lost
	var army := new_army()
	var cave_times: Array = []
	for c in todo:
		var lost_c := lost
		while not c.cleared and t - t0 < LIMIT_LAND:
			if alive(army).is_empty():
				army = new_army()
				row.armies += 1
			march(alive(army), c)
			fight(army, c, t0 + LIMIT_LAND)
		if not c.cleared:
			cave_times.append("%s not cleared (lost %d)" % [c.name, lost - lost_c])
			row.note = "%s not cleared in %d min" % [c.name, int(LIMIT_LAND / 60.0)]
			break
		cave_times.append("%d:%02d (lost %d)" % [int(t - t0) / 60, int(t - t0) % 60, lost - lost_c])
	row["time"] = t - t0
	row["cave_times"] = cave_times
	row.lost = lost - lost0
	row.ok = todo.all(func(c): return c.cleared)
	for u in alive(army):   # the next land gets its own army
		main.army.remove_unit(u)
	return row


## Microseconds per tick of the rules as they are now.
func speed() -> float:
	for i in 20:
		tick()
	var t1 := Time.get_ticks_usec()
	for i in SPEED_TICKS:
		tick()
	return float(Time.get_ticks_usec() - t1) / SPEED_TICKS


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	Village.forced = 1
	var id := "meadow"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			id = a.substr(6)
	await new_game(id)
	var st: Array = main.map_data.get("start_camera_tile", [23, 19])
	keep_tile = Vector2i(int(st[0]) - 1, int(st[1]) - 1)
	var why: String = main.economy.try_place(main.catalog.get_type("keep"), keep_tile)
	if why != "":
		print("grow sim: FAIL (the Keep didn't fit: %s)" % why)
		quit(1)
		return
	var us0 := speed()
	print("| Land | Size | Caves | Enemies | First cave waves | Cleared in | Each cave cleared at (soldiers lost there) | Armies of 6 | Lost | Result |")
	print("|---|---|---|---|---|---|---|---|---|---|")
	var all_ok := true
	var fmt := func(s): return "%d:%02d" % [int(s) / 60, int(s) % 60]
	for k in 6:
		var r: Dictionary = clear_land(k)
		await frames(2)   # the trigger grows the land at the end of the frame
		var grew: bool = main.growth.level == mini(k + 1, 5)
		if not r.ok:   # cleared by hand so the next lands still get measured
			for c in main.caves.caves.filter(func(c): return not c.cleared):
				clear_cave(main, c.id)
			await frames(2)
		all_ok = all_ok and r.ok and grew
		print("| %d | %dx%d | %d | x%.1f | %s | %s | %s | %d | %d | %s |" % [k, r.size.x, r.size.y, r.caves, r.mult, r.waves,
			fmt.call(r.time), ", ".join(r.cave_times), r.armies, r.lost,
			("PASS" if grew else "FAIL (no growth)") if r.ok else "FAIL " + r.note])
	all_ok = all_ok and main.growth.level == 5 and main.model.bounds.size == Vector2i(168, 140)
	var us5 := speed()
	print("speed: the rules take %.0f us/tick on land 0 (48x40), %.0f us/tick at the 5th size (168x140)" % [us0, us5])
	print("grow sim: %s" % ("PASS" if all_ok else "FAIL"))
	main.queue_free()
	await frames(2)
	Village.forced = -1
	quit(0 if all_ok else 1)
