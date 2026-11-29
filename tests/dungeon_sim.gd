extends SceneTree
## Dungeon balance run (simulated time, the real rules). Run:
##   godot --headless --path . -s res://tests/dungeon_sim.gd [-- --party=6 --levels=3 --cave=hollow]
## A fresh party (half Shieldmen, half Archers, full HP) goes into the
## dungeon at each level and plays like a careful player:
##   - fight the nearest enemy outside the boss room (soldiers also defend
##     themselves on their own)
##   - after each kill, rest until everyone is back to 80 % HP if someone is
##     under 50 %
##   - break the door, rest, then attack the boss (no dodging)
##   - after the boss: Leave order
## Prints one line per level and PASS when level 1 and level 2 are cleared
## with at least one survivor in under 6 minutes each.

const DT := 1.0 / 30.0
const LIMIT := 600.0

var main: Node
var w: Node2D
var t := 0.0


func _initialize() -> void:
	var party := 6
	var levels := 3
	var cave_id := "hollow"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--party="):
			party = int(a.substr(8))
		elif a.begins_with("--levels="):
			levels = int(a.substr(9))
		elif a.begins_with("--cave="):
			cave_id = a.substr(7)
	SettingsStore.default_path = "user://test_settings.cfg"
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.army.animate = false
	main.caves.set_process(false)
	main.dungeons.set_process(false)
	main.set_process(false)
	var e: Economy = main.economy
	for id in e.resources.ids:
		e.resources.stock[id] = 0.0
	e.try_place(main.catalog.get_type("keep"), Vector2i(22, 18))
	var cave: Dictionary = main.caves.get_cave(cave_id)
	while not cave.cleared:
		for u in main.army.enemies().filter(func(x): return x.cave == cave_id):
			main.army.kill(u)
		main.caves.tick(10.0)
	var ok := true
	print("| Level | Enemies (HP each) | Boss HP / hit | Door HP | Party | Door broken | Boss dead | Out | Lost | Reward paid |")
	print("|---|---|---|---|---|---|---|---|---|---|")
	for lvl in range(1, levels + 1):
		var r := run_level(cave, party)
		print(r.line)
		if lvl <= 2 and not (r.cleared and r.lost < party and r.boss_t < 360.0 and r.out):
			ok = false
	print("dungeon balance: %s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


func step(seconds: float, done: Callable = Callable()) -> bool:
	var end := t + seconds
	while t < end:
		for wd in main.dungeons.worlds.values():
			wd.army.animate = false
			wd.set_process(false)
		main.army.step(DT)
		for wd in main.dungeons.worlds.values():
			wd.army.step(DT)
			wd.tick(DT)
		main.dungeons.tick()
		t += DT
		if done.is_valid() and done.call():
			return true
	return false


func fmt(s: float) -> String:
	return "%d:%02d" % [floori(s / 60.0), floori(s) % 60]


func soldiers() -> Array:
	return w.army.soldiers()


func needs_rest() -> bool:
	return soldiers().any(func(u): return u.hp * 2 < u.max_hp)


func rest() -> void:
	step(60.0, func(): return soldiers().all(func(u): return u.hp * 5 >= u.max_hp * 4) \
		or soldiers().any(func(u): return u.order == "attack"))


func run_level(cave: Dictionary, n: int) -> Dictionary:
	t = 0.0
	var near: Vector2i = cave.tile + Vector2i(-1, 4)
	var list := []
	list += main.army.spawn_party("melee", n / 2, near)
	list += main.army.spawn_party("ranged", n - n / 2, near + Vector2i(-2, 1))
	main.army._select(list, false)
	main.dungeons.on_cave_click(cave.tile)
	step(30.0, func(): return main.dungeons.worlds.has(cave.id) and main.dungeons.worlds[cave.id].soldier_count() == list.size())
	w = main.dungeons.worlds[cave.id]
	if w.boss_dead or w.soldier_count() != list.size():
		return {"line": "| ? | the previous party never left: run not fresh |", "out": false, "cleared": false, "lost": n, "boss_t": 9999.0}
	var lvl: int = w.level
	var sk: Dictionary = w.scaled_def("skeleton")
	var mg: Dictionary = w.scaled_def("skeleton_mage")
	var bs: Dictionary = w.scaled_def("boss")
	var dr: Dictionary = w.scaled_def("door")
	var foes_desc := "%d (skel %d, mage %d)" % [w.enemy_count() - 1, sk.hp, mg.hp]
	var e: Economy = main.economy
	for r in e.resources.ids:
		e.resources.stock[r] = 0.0     # so the full reward shows (no cap cut)
	var before := {}
	for r in e.resources.ids:
		before[r] = e.resources.stock[r]
	var door_t := -1.0
	var boss_t := -1.0
	var out_t := -1.0
	var start := t
	# Rooms.
	while t - start < LIMIT and not soldiers().is_empty():
		var foes: Array = w.army.enemies().filter(func(u): return not u.get("static", false) \
			and u.uid != w.boss_uid and not w.boss_room.has_point(w.army.tile_of(u)))
		if foes.is_empty():
			break
		var c := Vector2.ZERO
		for u in soldiers():
			c += u.pos
		c /= soldiers().size()
		foes.sort_custom(func(a, b): return a.pos.distance_to(c) < b.pos.distance_to(c))
		var target: Dictionary = foes[0]
		w.army.order_attack(soldiers(), target)
		step(40.0, func(): return not w.army.is_alive(target.uid) or soldiers().is_empty())
		step(1.0, func(): return soldiers().is_empty())
		if needs_rest() and not soldiers().is_empty():
			rest()
	# Door.
	if not soldiers().is_empty() and w.army.is_alive(w.door_uid):
		if needs_rest():
			rest()
		w.army.order_attack(soldiers(), w.army.get_unit(w.door_uid))
		step(120.0, func(): return w.door_open or soldiers().is_empty())
		if w.door_open:
			door_t = t - start
	# Boss.
	if not soldiers().is_empty() and w.door_open:
		w.army.order_attack(soldiers(), w.army.get_unit(w.boss_uid))
		step(30.0, func(): return soldiers().is_empty() or w.boss_dead)
		if not w.boss_dead and not soldiers().is_empty():
			rest()
		while not w.boss_dead and not soldiers().is_empty() and t - start < LIMIT:
			if soldiers().any(func(u): return u.order != "attack"):
				w.army.order_attack(soldiers().filter(func(u): return u.order != "attack"), w.army.get_unit(w.boss_uid))
			step(1.0, func(): return soldiers().is_empty() or w.boss_dead)
		if w.boss_dead:
			boss_t = t - start
	var survivors: int = soldiers().size()
	var hp_left: Array = soldiers().map(func(u): return "%d/%d" % [u.hp, u.max_hp])
	var paid := {}
	for r in e.resources.ids:
		var d := int(e.resources.stock[r] - before[r])
		if d > 0:
			paid[r] = d
	if survivors > 0:
		w.army._select(soldiers(), false)
		w.order_leave(soldiers())
		step(60.0, func(): return w.soldier_count() == 0)
		if w.soldier_count() == 0:
			out_t = t - start
		else:
			for u in soldiers():
				print("  stuck: %s tile %s goal %s order %s leaving %s path %d" % [u.kind, w.army.tile_of(u), u.goal, u.order, u.get("leaving", false), u.path.size()])
			for u in w.army.enemies():
				print("  enemy left: %s %s hp %d" % [u.kind, w.army.tile_of(u), u.hp])
	# Survivors back in town go home (not reused: every level gets a fresh party).
	for u in main.army.soldiers():
		main.army.kill(u)
	var lost := n - survivors
	var line := "| %d | %s | %d / %d | %d | %d (%d melee, %d archers) | %s | %s | %s | %d %s | %s |" % [lvl, foes_desc,
		bs.hp, bs.damage, dr.hp, n, n / 2, n - n / 2,
		fmt(door_t) if door_t >= 0 else "-", fmt(boss_t) if boss_t >= 0 else "-",
		fmt(out_t) if out_t >= 0 else "-", lost, str(hp_left), main.economy.amounts_text(paid) if not paid.is_empty() else "nothing"]
	return {"line": line, "out": out_t >= 0.0, "cleared": boss_t >= 0.0, "lost": lost, "boss_t": boss_t if boss_t >= 0 else 9999.0}
