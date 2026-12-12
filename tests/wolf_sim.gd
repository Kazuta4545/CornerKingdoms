extends "res://tests/test_base.gd"
## Wolf simulation (ALIVE stage 7): simulated time, real rules, village mode,
## trees on (as in the played game). The same small town (Keep, two Houses, a
## Storehouse, a Woodcutter, a Quarry, a Farm; no soldiers) is played twice for
## MINUTES of game time under the real Ironjaw Clan raids (raids.gd: the first
## party at 5:00, then every 2 min and bolder): once with the wolf held off, once
## by the real rule (it digs its Den `dig_after_seconds` after the Keep, 3 min,
## data/wolf.json; wolf.gd forced = 1 here, as in the real game). So the
## difference is the wolf's.
## Prints, per run: when the Den was dug, raiders that came, raiders killed and
## who landed the last blow, the wolf's deaths, the Wood and Stone it carried in,
## building hits taken and buildings lost, and the stock at the end. Like a
## player who keeps building, the town spends its Wood and Stone down to SPEND_TO
## every minute, so the store has room (a full store sends the wolf to rest).
## PASS = with it the wolf kills raiders, carries in both Wood and Stone, and the
## town loses no more buildings than without it.
##   godot --headless --path . -s res://tests/wolf_sim.gd [-- --map=<id>] [--minutes=30]

const Village := preload("res://scripts/village.gd")
const TreesScript := preload("res://scripts/trees.gd")
const WolfScript := preload("res://scripts/wolf.gd")
const DT := 0.1
const SPEND_TO := 100.0

var main: Node
var t := 0.0
var map_id := "meadow"
var minutes := 30.0


func tick() -> void:
	main.town.tick(DT)
	main.caves.tick(DT)
	main.raids.tick(DT)
	main.army.step(DT)
	if main.get("research"):
		main.research.tick(DT)
	t += DT


func new_game() -> void:
	MapCatalog.pending_new = map_id
	main = load("res://scenes/main.tscn").instantiate()
	main.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(main)
	await frames(2)
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.dungeons.set_process(false)
	if main.get("research"):
		main.research.set_process(false)
	t = 0.0


## Place `type` at the free origin nearest `want` (a spiral out to 8 tiles).
func put(type: String, want: Vector2i) -> Vector2i:
	var e: Economy = main.economy
	var def: Dictionary = main.catalog.get_type(type)
	for r in 9:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var at := want + Vector2i(dx, dy)
				if e.try_place(def, at) == "":
					return at
	print("  could not place %s near %s: %s" % [type, want, e.try_place(def, want)])
	return Vector2i(-1, -1)


func clock(secs: float) -> String:
	return "%d:%02d" % [int(secs) / 60, int(secs) % 60] if secs >= 0.0 else "never"


func run(with_wolf: bool) -> Dictionary:
	await new_game()
	var e: Economy = main.economy
	for r in e.resources.ids:
		e.resources.stock[r] = maxf(float(e.resources.stock[r]), 300.0)
	var st: Array = main.map_data.get("start_camera_tile", [24, 40])
	var start := Vector2i(int(st[0]), int(st[1]))
	put("keep", start - Vector2i(1, 1))
	put("house", start + Vector2i(-5, -1))
	put("house", start + Vector2i(3, -1))
	put("storehouse", start + Vector2i(-2, 4))
	put("woodcutter", start + Vector2i(1, 4))
	put("quarry", start + Vector2i(-6, 4))
	put("farm", start + Vector2i(4, 3))
	var wolf = main.town.wolf
	if not with_wolf:
		wolf.dig_left = INF   # held off: no Den, no wolf this run
	var buildings0: int = main.model.buildings_view().size()
	var raiders := {}
	var killed := [0]
	var hits := [0]
	var lost := [0]
	var dug := [-1.0]
	var by := {}
	main.army.unit_died.connect(func(u):
		if u.has("wolf"):
			var k: Dictionary = main.army.get_unit(int(u.get("last_hit_uid", 0)))
			print("  %s the wolf fell at %s, last hit by %s (%s), its task %s" % [clock(t), main.army.tile_of(u),
				str(k.get("kind", "?")), str(u.get("last_hit_side", "?")), str(u.get("wtask", "?"))])
		if not u.has("raid"):
			return
		killed[0] += 1
		var k: Dictionary = main.army.get_unit(int(u.get("last_hit_uid", 0)))
		var who := str(k.get("kind", "?")) if not k.is_empty() else str(u.get("last_hit_side", "?"))
		by[who] = int(by.get(who, 0)) + 1)
	main.army.building_struck.connect(func(_id, src): if str(src.get("side", "")) == "enemy": hits[0] += 1)
	var lost_kinds := []
	main.building_hp.destroyed.connect(func(_id, info):
		lost[0] += 1
		lost_kinds.append("%s at %s" % [str(info.get("type", "?")), clock(t)]))
	main.model.building_placed.connect(func(id):
		if str(main.model.get_building(id).get("type", "")) == "wolf_den" and dug[0] < 0.0:
			dug[0] = t)
	var steps := roundi(minutes * 60.0 / DT)
	var t0 := Time.get_ticks_msec()
	for i in steps:
		tick()
		if i % 10 == 0:
			for u in main.army.units:
				if u.has("raid"):
					raiders[int(u.uid)] = true
		if i % 600 == 599:
			for r in ["wood", "stone"]:
				var over := float(e.resources.get_amount(r)) - SPEND_TO
				if over > 0.0:
					e.resources.add(r, -over)
	var row := {"wolf": with_wolf, "dug": dug[0], "raiders": raiders.size(), "killed": killed[0], "by": by,
		"by_wolf": int(wolf.kills), "wolf_deaths": int(wolf.deaths),
		"wood": int(wolf.delivered.get("wood", 0)), "stone": int(wolf.delivered.get("stone", 0)),
		"hits": hits[0], "lost": lost[0], "lost_kinds": lost_kinds, "buildings": "%d -> %d" % [buildings0, main.model.buildings_view().size()],
		"stock": "wood %d, stone %d, food %d" % [int(e.resources.get_amount("wood")), int(e.resources.get_amount("stone")),
			int(e.resources.get_amount("food"))],
		"secs": (Time.get_ticks_msec() - t0) / 1000.0}
	print("WOLF_SIM map=%s wolf=%d dug=%s min=%d raiders=%d killed=%d by=%s by_wolf=%d wolf_deaths=%d wood=%d stone=%d hits=%d lost=%d %s buildings=%s stock=[%s] (%.1f s)" % [
		map_id, int(with_wolf), clock(float(row.dug)), int(minutes), row.raiders, row.killed, str(by), row.by_wolf, row.wolf_deaths,
		row.wood, row.stone, row.hits, row.lost, str(lost_kinds), row.buildings, row.stock, row.secs])
	main.queue_free()
	await frames(2)
	return row


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			map_id = a.substr(6)
		if a.begins_with("--minutes="):
			minutes = float(a.substr(10))
	if not MapCatalog.exists(map_id):
		check(false, "no map called %s" % map_id)
		finish("wolf sim")
		return
	Village.forced = 1
	TreesScript.forced = 1
	WolfScript.forced = 1
	print("wolf sim: %s, %d min of clan raids, no soldiers; the wolf held off, then by the real rule" % [map_id, int(minutes)])
	var without := await run(false)
	var with := await run(true)
	check(float(without.dug) < 0.0 and int(without.wood) == 0, "held off: no Den, nothing carried")
	check(float(with.dug) >= 0.0, "the wolf dug its Den (%s)" % clock(float(with.dug)))
	check(int(with.by_wolf) >= 1, "the wolf killed raiders (%d of %d)" % [int(with.by_wolf), int(with.raiders)])
	check(int(with.wood) > 0 and int(with.stone) > 0, "it carried in Wood and Stone (%d, %d)" % [int(with.wood), int(with.stone)])
	check(int(with.lost) <= int(without.lost), "the town lost no more buildings with it (%d vs %d)" % [int(with.lost), int(without.lost)])
	Village.forced = -1
	TreesScript.forced = -1
	WolfScript.forced = -1
	finish("wolf sim")
