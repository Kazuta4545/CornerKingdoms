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
##
## --job=gather|build|hunt|free (the wolf's jobs, WOLF_CREATURE_PLAN.md section 10):
## one run, the wolf set to that job from the start, with steady work for it, and
## a WOLF_JOB line: the form it reached and when (game clock and minutes after it
## arrived), its spirit at the end, kills, camp buildings wrecked, camps won,
## resources carried (hauled and to sites), sites built, its powers used, the
## town's buildings lost, and hits of the wolf on the player's buildings (must be 0).
##   gather  the store is spent down to SPEND_TO every minute (room to haul into);
##   build   construction on, no villager builder: a new building is placed
##           whenever no site waits (every resource topped up to 300 every
##           minute: a Quarry site wants Food, and the town eats it);
##   hunt    the map's camps (and their bases, growing on their own clock), then
##           the raids on the town's land; the store is left to the economy (the
##           town needs no hauling: the every-minute spend-down is Gather's case;
##           with it a Hunt wolf hauls between raids and, by the rule that the
##           stat counts everything, a calm map makes it light).
## The town is a played one, defended as a player defends it: a garrison of 3
## Shieldmen and 2 Archers, one more Shieldman every 3 min (a Barracks' pace, up to
## 12), each idle soldier running at the nearest raider inside the town (within
## DEFEND tiles of the Keep, as raid_sim), and the Keep held (its HP topped up every
## tick). Without that the raids (bolder every 2 min) take the undefended Keep
## between 5:54 and 26 min and the wolf, whatever its job, spends the run biting
## raiders back (Meadow on Gather: 33 fights, 42 kills, 4 deaths; it ends a Night
## Pelt): that measures an undefended town, not steady use of a job. Other buildings
## can fall (counted).
## PASS = gather and build reach the Frost Warden, hunt the Night Pelt; the wolf
## never struck a building of the player's.
##   godot --headless --path . -s res://tests/wolf_sim.gd -- --map=<id> --job=hunt [--minutes=30]
##   -- --weather=off|natural|rain|fog|storm|snow (Dusk A-weather; off = today)

const Village := preload("res://scripts/village.gd")
const TreesScript := preload("res://scripts/trees.gd")
const WolfScript := preload("res://scripts/wolf.gd")
const ConstructionScript := preload("res://scripts/construction.gd")
const QUEUE := ["house", "farm", "woodcutter", "house", "quarry", "storehouse", "house", "market"]
const DT := 0.1
const SPEND_TO := 100.0

var main: Node
var t := 0.0
var map_id := "meadow"
var minutes := 30.0
var job := ""
var arena := ""   # --level=N (one level) or --level=all (level 1, mid, top): how many raiders at once it beats
const DEFEND := 14.0       # tiles from the Keep: a raider inside is the garrison's (as raid_sim)
const GARRISON_MAX := 12
var trace := false   # --trace: one line a minute (spirit, form, task, the pushes so far)
var weather_mode := "off"   # --weather=off|natural|rain|fog|storm|snow (Dusk A-weather)


func tick() -> void:
	main.town.tick(DT)
	main.caves.tick(DT)
	main.raids.tick(DT)
	main.army.step(DT)
	if main.get("research"):
		main.research.tick(DT)
	_weather_tick(DT)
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


## Place `type` at the free origin nearest `want` (a spiral out to `reach` tiles;
## with `stride` 3 only every third tile each way, so 2 x 2 buildings keep one-tile
## lanes between them, as a town with roads does).
func put(type: String, want: Vector2i, reach := 8, quiet := false, stride := 1) -> Vector2i:
	var e: Economy = main.economy
	var def: Dictionary = main.catalog.get_type(type)
	for r in reach + 1:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r or posmod(dx, stride) != 0 or posmod(dy, stride) != 0:
					continue
				var at := want + Vector2i(dx, dy)
				if e.try_place(def, at) == "":
					return at
	if not quiet:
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


## One run with the wolf on `job` from the start (see the header).
func run_job() -> Dictionary:
	if job == "build":
		ConstructionScript.forced = 1
	await new_game()
	var e: Economy = main.economy
	for r in e.resources.ids:
		e.resources.stock[r] = maxf(float(e.resources.stock[r]), 300.0)
	var st: Array = main.map_data.get("start_camera_tile", [24, 40])
	var start := Vector2i(int(st[0]), int(st[1]))
	var con = main.town.construction
	for p in [["keep", Vector2i(-1, -1)], ["house", Vector2i(-5, -1)], ["house", Vector2i(3, -1)], ["storehouse", Vector2i(-2, 4)],
			["woodcutter", Vector2i(1, 4)], ["quarry", Vector2i(-6, 4)], ["farm", Vector2i(4, 3)]]:
		put(str(p[0]), start + Vector2i(p[1]))
		if con != null:
			for id in con.sites.keys():
				con._finish(int(id))   # the starting town stands at once
	if con != null:
		main.town.set_builders_wanted(0)   # no villager builder: the sites are the wolf's
		main.territory.bonus = 12.0        # land for a steady queue of sites (a grown town's)
		main.territory._dirty = true
	var garrison: Array = []
	for p in [["melee", Vector2i(-2, -4)], ["melee", Vector2i(0, -4)], ["melee", Vector2i(2, -4)], ["ranged", Vector2i(-1, -3)], ["ranged", Vector2i(1, -3)]]:
		garrison.append(main.army.spawn(str(p[0]), start + Vector2i(p[1])))
	var wolf = main.town.wolf
	wolf.set_job(job)
	var arrived := [-1.0]
	wolf.arrived.connect(func(): if arrived[0] < 0.0: arrived[0] = t)
	var reached := {}
	wolf.form_changed.connect(func(_a, b):
		print("  %s the wolf is a %s (spirit %+.1f)" % [clock(t), wolf.form_name(b), float(wolf.spirit)])
		if not reached.has(b):
			reached[b] = t)
	var own_hits := [0]
	var camp_cells := {}
	main.army.building_struck.connect(func(id, src):
		if src.has("wolf") and main.town.camps.camp_of_cell(Vector2i(main.model.get_building(id).get("origin", Vector2i(-1, -1)))).is_empty():
			own_hits[0] += 1)
	var lost := [0]
	main.building_hp.destroyed.connect(func(_id, info):
		if main.town.camps.camp_of_cell(Vector2i(info.get("origin", Vector2i(-1, -1)))).is_empty():
			lost[0] += 1
			print("  %s lost: %s at %s" % [clock(t), str(info.get("type", "?")), info.get("origin", "?")]))
	var built := [0]
	var k := [0]
	var fights := {}         # --trace: how each fight began (job, who, distance in tiles)
	var was_fight := [false]
	var steps := roundi(minutes * 60.0 / DT)
	var t0 := Time.get_ticks_msec()
	for i in steps:
		tick()
		if i % 1800 == 1799 and garrison.size() < GARRISON_MAX:
			garrison.append(main.army.spawn("melee", start + Vector2i(0, -4)))   # the Barracks trains one
		if i % 10 == 0:
			var keep_c := Vector2(start) * 16.0
			for sd in garrison:
				if main.army.is_alive(int(sd.uid)) and str(sd.order) == "idle":
					var best := {}
					var bd := DEFEND * 16.0
					for o in main.army.units:
						if str(o.get("side", "")) == "enemy" and o.pos.distance_to(keep_c) <= bd:
							bd = o.pos.distance_to(keep_c)
							best = o
					if not best.is_empty():
						main.army.order_attack([sd], best)
		if true:
			var keep: int = main.territory.keep_id()
			var ks: Dictionary = main.building_hp.state.get(keep, {})
			if not ks.is_empty():
				ks.hp = ks.max   # the Keep is held
		if con != null:
			var before: int = con.count()
			if before == 0 and i % 50 == 0 and wolf.den_id() != 0:
				for _try in QUEUE.size():
					var type: String = QUEUE[k[0] % QUEUE.size()]
					k[0] += 1
					if put(type, start + Vector2i(0, 7), 15, true, 3) != Vector2i(-1, -1):   # inside the town's land
						built[0] += 1
						break
					if _try == QUEUE.size() - 1 and i % 3000 == 0:
						print("  %s no spot for a new building (%s: %s)" % [clock(t), type, e.try_place(main.catalog.get_type(type), start + Vector2i(0, 7))])
		if trace:
			var wu: Dictionary = wolf.unit()
			var ft := str(wu.get("wtask", "")) == "fight"
			if ft and not was_fight[0]:
				var tg: Dictionary = main.army.get_unit(int(wu.get("target", 0)))
				var why := "hitter" if int(wu.get("last_hit_uid", 0)) == int(wu.get("target", -1)) else "other"
				var key := "%s %s %s d%d" % [wolf.active_job(), why, str(tg.get("kind", "?")), roundi(wu.pos.distance_to(tg.get("pos", wu.pos)) / 16.0)]
				fights[key] = int(fights.get(key, 0)) + 1
			was_fight[0] = ft
		if trace and i % 600 == 599:
			var pu := []
			for kk in wolf.pushed:
				pu.append("%s %+.0f" % [str(kk).replace("_per_", "/"), float(wolf.pushed[kk])])
			print("  %s spirit %+.1f %s task %s job %s%s kills %d | %s" % [clock(t), float(wolf.spirit), str(wolf.form), str(wolf.unit().get("wtask", "-")),
				str(wolf.job), " (free will)" if wolf.falling_back else "", int(wolf.kills), ", ".join(pu)])
		if i % 600 == 599:
			if job == "build":
				for r in e.resources.ids:   # every material a site takes (a Quarry wants Food too)
					e.resources.stock[r] = maxf(float(e.resources.stock[r]), 300.0)
			for r in ["wood", "stone"]:
				if job == "gather":
					var over := float(e.resources.get_amount(r)) - SPEND_TO
					if over > 0.0:
						e.resources.add(r, -over)
	if trace:
		var ks := fights.keys()
		ks.sort()
		for kk in ks:
			print("  fights began: %s x%d" % [kk, int(fights[kk])])
	var goal := "night" if job == "hunt" else "frost"
	var won := 0
	for c in main.town.camps.camps:
		if c.won:
			won += 1
	var at: float = reached.get(goal, -1.0)
	var row := {"job": job, "form": str(wolf.form), "goal": goal, "reached": at,
		"after": (at - arrived[0]) / 60.0 if at >= 0.0 and arrived[0] >= 0.0 else -1.0, "spirit": float(wolf.spirit),
		"kills": int(wolf.kills), "wrecked": int(wolf.wrecked), "camps_won": won,
		"wood": int(wolf.delivered.get("wood", 0)), "stone": int(wolf.delivered.get("stone", 0)),
		"to_sites": roundi(float(wolf.pushed.get("site_per_unit", 0.0)) / float(wolf.cfg.spirit.push.site_per_unit)), "sites": built[0],
		"raises": int(wolf.raises), "dreads": int(wolf.dreads), "deaths": int(wolf.deaths),
		"lost": lost[0], "own_hits": own_hits[0], "secs": (Time.get_ticks_msec() - t0) / 1000.0}
	print("WOLF_JOB map=%s job=%s min=%d arrived=%s %s=%s (%.1f min after it came) end=%s spirit=%+.1f kills=%d wrecked=%d camps_won=%d wood=%d stone=%d to_sites=%d sites=%d raises=%d dreads=%d waters=%+.0f deaths=%d lost=%d own_hits=%d (%.1f s)" % [
		map_id, job, int(minutes), clock(arrived[0]), goal, clock(at), float(row.after), str(wolf.form), float(wolf.spirit),
		row.kills, row.wrecked, won, row.wood, row.stone, row.to_sites, row.sites, row.raises, row.dreads,
		float(wolf.pushed.get("water", 0.0)), row.deaths, row.lost, row.own_hits, row.secs])
	if con != null:
		for id in con.sites:
			var rec: Dictionary = con.sites[id]
			print("  a site still waits: %s at %s, %d%%, missing %s, wolf %s (%s), its job's work: %s" % [con.target_name(int(id)), rec.origin,
				con.percent(int(id)), str(con.missing(int(id))), str(main.army.tile_of(wolf.unit())) if not wolf.unit().is_empty() else "-",
				str(wolf.unit().get("wtask", "")), str(wolf.active_job())])
			var wu: Dictionary = wolf.unit()
			if not wu.is_empty():
				var stand: Vector2i = wolf._site_stand(wu, int(id))
				var store: Vector2i = wolf._store_tile(wu)
				var ps: Array = main.army.path_for(wu, stand) if stand != wolf.NONE else []
				print("  DBG stand=%s path=%d last=%s store=%s unc=%s fetchable=%s wants=%s stock wood %.0f food %.0f carry=%s/%d site=%s" % [stand, ps.size(), ps.back() if not ps.is_empty() else "-", store,
					str(wolf._uncommitted(int(id))), wolf._fetchable(int(id)), wolf._wants_site(int(id)), e.resources.get_amount("wood"), e.resources.get_amount("food"),
					str(wu.get("carry", "")), int(wu.get("carry_n", 0)), str(wu.get("site", 0))])
	main.queue_free()
	await frames(2)
	ConstructionScript.forced = -1
	return row


## How many orcs the wolf beats AT ONCE at `level` (data/wolf.json "levels"):
## waves of 1, 2, 3 ... orcs spawned round it, each wave starting from its full
## HP; stops at the first wave it loses. Prints WOLF_ARENA and returns the count.
func run_arena(level: int) -> Dictionary:
	await new_game()
	var st: Array = main.map_data.get("start_camera_tile", [24, 40])
	var start := Vector2i(int(st[0]), int(st[1]))
	put("keep", start - Vector2i(1, 1))
	var wolf = main.town.wolf
	var lv: Array = wolf.cfg.levels
	var li: int = clampi(level, 1, lv.size())
	wolf.xp = float(lv[li - 1].xp)
	wolf.level = li
	var den := Vector2i(-1, -1)
	for d in [Vector2i(4, 2), Vector2i(-4, 2), Vector2i(4, -2), Vector2i(-4, -2), Vector2i(0, 4)]:
		if wolf.dig_den(start + d):
			den = start + d
			break
	if den == Vector2i(-1, -1):
		print("WOLF_ARENA level=%d beats=0 (no room for the Den)" % li)
		main.queue_free()
		await frames(2)
		return {"level": li, "beats": 0, "max_hp": 0, "bite": 0, "steal": 0.0}
	for i in 1200:
		main.town.tick(DT)
		main.army.step(DT)
		var uu: Dictionary = wolf.unit()
		if not uu.is_empty() and str(uu.get("wtask", "")) != "arrive":
			break
	var uu0: Dictionary = wolf.unit()
	var beats := 0
	# A tight ring round the wolf: the orcs meet it at once (not trickling in).
	var ring: Array[Vector2i] = []
	for r in range(1, 5):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var c: Vector2i = den + Vector2i(-2, 3) + Vector2i(dx, dy)
				if main.army.grid_ok(main.army.astar, c) and main.model.terrain_at(c) == "" \
						and main.model.building_at(c) == GridModel.NO_BUILDING:
					ring.append(c)
	for n in range(1, 31):
		var u: Dictionary = wolf.unit()
		if u.is_empty():
			break
		for o in main.army.enemies():
			main.army.remove_unit(o)
		if ring.size() < n:
			break
		# fresh wave: level 1 form and cooldowns, full HP, standing on its tile
		var stand: Vector2i = ring[0] if not main.army.grid_ok(main.army.astar, den + Vector2i(-2, 3)) else den + Vector2i(-2, 3)
		if main.model.terrain_at(stand) != "" or main.model.building_at(stand) != GridModel.NO_BUILDING:
			stand = ring[0]
		u.pos = main.army.center_of(stand)
		u.goal = stand
		u.path.clear()
		u.order = "idle"
		u.wtask = "sit"
		u.wt = 999.0
		u.sweep_cd = 0.0
		u.stomp_cd = 0.0
		u.hp = u.max_hp
		# the arena holds the level fixed (no XP upgrades mid-wave)
		wolf.xp = -1000000.0
		wolf.level = li
		wolf.set_spirit(0.0)
		wolf._apply_look(u)
		u.hp = u.max_hp
		var den_id: int = main.model.building_at(den)
		var cave := str(main.caves.caves[0].id)
		var foes: Array = []
		for k in n:
			var t: Vector2i = ring[k]
			if t == stand:
				t = ring[n]
			var kind := "orc_archer" if k % 3 == 2 else "orc"   # a raider mix (archers shoot over the front)
			foes.append(main.army.spawn(kind, t, {"raid": den_id, "raid_home": Vector2i(t.x, 20),
				"raid_cave": cave, "raid_state": "march", "raid_stuck": 0.0, "order": "raid"}))
		var t0 := 0.0
		while t0 < 90.0 and not wolf.unit().is_empty():
			var living := 0
			for f in foes:
				if main.army.is_alive(int(f.uid)):
					living += 1
			if living == 0:
				break
			main.town.tick(DT)
			main.army.step(DT)
			var ds: Dictionary = main.building_hp.state.get(den_id, {})
			if not ds.is_empty():
				ds.hp = ds.max
			t0 += DT

		if wolf.unit().is_empty():
			print("  arena L%d n=%d: the wolf fell at %.1f s" % [li, n, t0])
			break
		var left := 0
		for f in foes:
			if main.army.is_alive(int(f.uid)):
				left += 1
		if left > 0:
			print("  arena L%d n=%d: %d orcs left at %.1f s, wolf %d/%d" % [li, n, left, t0, int(u.hp), int(u.max_hp)])
			break
		beats = n
	var u: Dictionary = wolf.unit()
	var max_hp := int(u.max_hp) if not u.is_empty() else int(lv[li - 1].hp)
	var bite := int(main.army.damage_of(u)) if not u.is_empty() else int(main.army.def_of({"kind": "wolf"}).get("damage", 0))
	print("WOLF_ARENA level=%d beats=%d raiders at once (2/3 orc, 1/3 archer; max HP %d, bite %d, life steal %.0f%%, ring %d)" % [
		li, beats, int(lv[li - 1].hp), roundi(float(main.army.def_of({"kind": "wolf"}).get("damage", 0)) * float(lv[li - 1].damage_mult)),
		float(lv[li - 1].life_steal) * 100.0, ring.size()])
	main.queue_free()
	await frames(2)
	return {"level": li, "beats": beats, "max_hp": max_hp, "bite": bite, "steal": float(lv[li - 1].life_steal)}


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			map_id = a.substr(6)
		if a.begins_with("--minutes="):
			minutes = float(a.substr(10))
		if a.begins_with("--job="):
			job = a.substr(6)
		if a == "--trace":
			trace = true
		if a.begins_with("--level="):
			arena = a.substr(8)
		if a.begins_with("--weather="):
			weather_mode = a.substr(10)
	_apply_weather()
	if not MapCatalog.exists(map_id):
		check(false, "no map called %s" % map_id)
		finish("wolf sim")
		return
	Village.forced = 1
	TreesScript.forced = 1
	WolfScript.forced = 1
	if arena != "":
		var levels: Array = []
		if arena == "all":
			for l in [1, 3, 5]:
				levels.append(l)
		else:
			levels.append(int(arena))
		for l in levels:
			await run_arena(l)
		Village.forced = -1
		TreesScript.forced = -1
		WolfScript.forced = -1
		Weather.reset()
		finish("wolf sim")
		return
	if job != "":
		if not ["free", "gather", "build", "hunt"].has(job):
			check(false, "no job called %s" % job)
		else:
			print("wolf sim: %s, %d min, the wolf on %s from the start" % [map_id, int(minutes), job])
			var row := await run_job()
			if job != "free":
				check(float(row.reached) >= 0.0, "it became a %s (%s)" % ["Night Pelt" if job == "hunt" else "Frost Warden", clock(float(row.reached))])
			check(int(row.own_hits) == 0, "it never struck a building of the player's (%d)" % int(row.own_hits))
		Village.forced = -1
		TreesScript.forced = -1
		WolfScript.forced = -1
		Weather.reset()
		finish("wolf sim")
		return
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
	Weather.reset()
	finish("wolf sim")


## Dusk A-weather: the --weather= switch. off = today's behaviour, natural = the
## real schedule on the game clock, rain / fog / storm / snow = that kind held
## for the whole run.
func _apply_weather() -> void:
	Weather.pinned = ""
	Weather.forced = -1
	if weather_mode == "natural":
		Weather.forced = 1
	elif ["rain", "fog", "storm", "snow"].has(weather_mode):
		Weather.forced = 1
		Weather.pinned = weather_mode
	elif weather_mode != "off":
		push_error("unknown --weather=%s" % weather_mode)
	print("weather: %s" % weather_mode)


## The game clock's weather step for --weather=natural (off and a pinned kind
## need none: the statics read the pinned kind).
func _weather_tick(dt: float) -> void:
	if weather_mode == "natural" and main != null:
		var wn = main.get_node_or_null("Weather")
		if wn != null:
			wn.tick(dt)
