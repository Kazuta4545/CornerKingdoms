extends "res://tests/test_base.gd"
## Burrow baseline (Raid burrows, stage 0; docs/archive/RAID_0_BASELINE.md). Raids as they
## are TODAY, land size by land size. Nothing in the rules changes: this only
## measures, and the table is copied into PROGRESS.md.
##
## For each land size 0..5 the sim starts a fresh meadow game (village mode ON:
## the real game, so neutral camps and trees exist; the land is grown by
## scripts/map_growth.gd `grow_next()` called by hand, so no cave clearing is
## needed), builds the SAME stated defence and sends the real faction raids:
##   town: the north_raid_sim town (Keep at (22,18), Storehouse, 3 Houses,
##         2 Woodcutters, Farm, Quarry, Barracks); a tree sits on the 2nd
##         Woodcutter's tile in village mode, so that building moves to the
##         nearest free tile and every land gets the same 10 buildings;
##   defence: 6 soldiers beside the Keep with NO orders (3 Shieldmen and 3
##         Archers, spawned as north_raid_sim spawns them); idle soldiers fight
##         on their own inside army.gd `defend_radius`, and never move beyond it;
##   raids: the real clock (data/hostile_settlements.json, first raid at 300 s
##         from the Keep, 150 s apart, shortened 12 s per stage).
## Cave waves are frozen (caves.tick is not called) so every row is the raid
## rules alone; the land's caves still exist and still count in the map.
##
## TWO ROWS PER LAND SIZE, because today's raids rarely reach the town:
##   "as today"      raids target what pick_faction_target() picks, and that
##                   prefers a neutral camp with guards over the Keep. The
##                   "went for" line says where the 3 raids really went; when
##                   that is a camp, the defence never fights.
##   "raid on town"  the camps are marked cleared for the run (camps.gd `lost`,
##                   the flag pick_faction_target() already skips) so the SAME
##                   raids march on the Keep. That row measures the defence and
##                   is what stage 3 compares against.
##
## A raid counts as SURVIVED when the Keep is still standing once all of its
## raiders have gone (killed, or walked back to the burrow). Buildings lost
## counts every building destroyed (the Keep included).
##
## Then the stress row: 18 raiders at once on the 168x140 map, all sent at the
## Keep (the faction clock is held at 1e9 s so no normal raid joins them), same
## town and defence.
## "us" = median microseconds of a full rules tick (economy, barracks, raids,
## army, buildings) while a raider was alive. Wall-clock: it varies a few per
## cent between runs; every other column is the same every run.
##   godot --headless --path . -s res://tests/burrow_sim.gd

const DT := 0.1
const Village := preload("res://scripts/village.gd")
const LAND_CAP := 900.0     ## seconds one land gets for its 3 raids to be over
const STRESS_CAP := 600.0
const STRESS_N := 18
const BUILD := [["keep", Vector2i(22, 18)], ["house", Vector2i(19, 17)], ["storehouse", Vector2i(21, 22)],
	["woodcutter", Vector2i(22, 22)], ["farm", Vector2i(26, 15)], ["woodcutter", Vector2i(20, 22)],
	["quarry", Vector2i(18, 21)], ["house", Vector2i(19, 14)], ["barracks", Vector2i(26, 21)],
	["house", Vector2i(28, 17)]]

var main: Node
var t := 0.0
var lost := [0, 0]          ## [soldiers, raiders]
var destroyed: Array = []   ## building ids the building_hp rules destroyed
var tick_times: Array[int] = []   ## us of every timed tick (median is the row)


func _tick() -> void:
	main.economy.tick(DT)
	main.barracks.tick(DT)
	main.raids.tick(DT)
	main.army.step(DT)
	main.building_hp.tick(DT)
	t += DT


## One rules tick, timed while a raider is alive.
func step() -> void:
	if main.raids.raiders().is_empty():
		_tick()
		return
	var t0 := Time.get_ticks_usec()
	_tick()
	tick_times.append(Time.get_ticks_usec() - t0)


func _on_died(u: Dictionary) -> void:
	lost[0 if u.side == "player" else 1] += 1


func _on_destroyed(id: int, _info: Dictionary) -> void:
	destroyed.append(id)


## A fresh game on the meadow (Main's processing off before it enters the tree,
## as in grow_sim, so only step() moves the rules and every run is the same).
func new_game() -> void:
	MapCatalog.pending_new = "meadow"
	main = load("res://scenes/main.tscn").instantiate()
	main.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(main)
	await frames(2)
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.dungeons.set_process(false)
	main.army.unit_died.connect(_on_died)
	main.building_hp.destroyed.connect(_on_destroyed)
	t = 0.0
	lost = [0, 0]
	destroyed = []
	tick_times = []


## First free tile (nearest ring first) around `at` where `type` fits.
func _free_tile(type: String, at: Vector2i) -> Vector2i:
	for r in range(1, 8):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var t := at + Vector2i(dx, dy)
				if main.economy.try_place(main.catalog.get_type(type), t) == "":
					return t
	return Vector2i(-1, -1)


## The same town on every land: north_raid_sim's layout, with any tile that is
## blocked (the 2nd Woodcutter sits on the Storehouse in that layout) moved to
## the nearest free tile. Returns how many buildings stand.
func build_town() -> int:
	var e: Economy = main.economy
	var cat: BuildingCatalog = main.catalog
	for r in ["food", "wood", "stone", "gold"]:
		e.resources.add(r, 100)
	for b in BUILD:
		var why := e.try_place(cat.get_type(b[0]), b[1])
		if why != "":
			var at := _free_tile(str(b[0]), b[1])
			if at != Vector2i(-1, -1):
				print("    town: %s at %s blocked (%s); placed at %s" % [b[0], b[1], why, at])
				why = ""
			if at == Vector2i(-1, -1):
				print("    ! %s at %s did not fit: %s" % [b[0], b[1], why])
	return main.model.get_all_buildings().size()


## The raid clock starts when the town is ready, as a player's would: 3 raids,
## 150 s apart from stage 0 (data/hostile_settlements.json), first at 300 s.
func reset_clock() -> void:
	main.raids.faction_state.elapsed = 0.0
	main.raids.faction_state.stage = 0
	main.raids.faction_state.next_in = float(main.raids.hostile.get("first_raid", 300.0))


## pick_faction_target() skips a camp that is won or lost. Marking them lost for
## a run makes the same raids march on the town instead.
func hide_camps() -> int:
	var camps = main.raids.town.camps
	var n := 0
	if camps == null:
		return 0
	for c in camps.camps:
		c["lost"] = true
		n += 1
	return n


## The stated defence: 6 soldiers by the Keep, no orders.
func spawn_defence() -> void:
	for i in 6:
		main.army.spawn("melee" if i % 2 == 0 else "ranged", Vector2i(24 + i % 3, 25 + i / 3))


## The target a batch of raiders was sent at (army.gd raid/raid_camp fields).
func target_of(u: Dictionary) -> String:
	if u.has("raid_camp"):
		var camps = main.raids.town.camps
		var c: Dictionary = camps.get_camp(str(u.raid_camp)) if camps != null else {}
		return "camp %s" % c.get("name", str(u.raid_camp))
	var info: Dictionary = main.model.get_building(int(u.get("raid", -1)))
	if info.is_empty():
		return "none"
	return str(main.catalog.get_type(str(info.type)).get("name", info.type))


func camp_count() -> int:
	var camps = main.raids.town.camps
	return camps.camps.size() if camps != null else 0


## Median of the timed rules ticks, in microseconds (a busy PC's spikes barely
## move the median; the mean did). 0 when no tick was timed.
func median_us() -> int:
	if tick_times.is_empty():
		return 0
	var sorted := tick_times.duplicate()
	sorted.sort()
	return int(sorted[sorted.size() / 2])


func raider_count() -> int:
	return main.raids.raiders().size()


## The Keep's HP as "now/max", or "destroyed" once it is gone (building_hp owns
## the HP; a destroyed building's entry is removed).
func keep_hp() -> String:
	var keep: int = main.territory.keep_id()
	if main.model.get_building(keep).is_empty():
		return "destroyed"
	return "%d/%d" % [main.building_hp.hp_of(keep), main.building_hp.max_of(keep)]


## 3 real raids on land size `k`; `to_town` marks the neutral camps cleared
## first so the raids come at the Keep instead of the camp.
func run_land(k: int, to_town: bool) -> Dictionary:
	await new_game()
	for i in k:
		main.growth.grow_next(false)
	var buildings0: int = build_town()
	reset_clock()
	var keep: int = main.territory.keep_id()
	var hidden := hide_camps() if to_town else 0
	spawn_defence()
	var row := {"land": k, "size": main.model.bounds.size, "caves": main.caves.caves.size(),
		"sizes": [], "survived": 0, "soldiers": 0, "buildings": 0, "us": 0.0, "peak": 0,
		"targets": [], "resolved": [], "camps": camp_count(), "hidden": hidden,
		"b0": buildings0, "kills": 0, "hp": ""}
	var seen: Array = []
	var tracked := {}
	var t0 := t
	var done := false
	while t - t0 < LAND_CAP and not done:
		var before := int(main.raids.faction_state.sent)
		step()
		row.peak = maxi(row.peak, raider_count())
		if int(main.raids.faction_state.sent) > before and seen.size() < 3:
			var uids: Array = []
			var name := ""
			for u in main.raids.raiders():
				if tracked.has(u.uid):
					continue
				tracked[u.uid] = true
				uids.append(u.uid)
				if name == "":
					name = target_of(u)
			row.sizes.append(uids.size())
			row.targets.append("%s (%d)" % [name, uids.size()])
			seen.append({"uids": uids, "done": false})
		for r in seen:
			if r.done:
				continue
			if not r.uids.any(func(id): return main.army.is_alive(id)):
				r.done = true
				row.resolved.append(snappedf(t - t0, 0.1))
				if not main.model.get_building(keep).is_empty():
					row.survived += 1
		done = seen.size() >= 3 and seen.all(func(r): return r.done)
		if main.model.get_building(keep).is_empty():
			break
	row.soldiers = lost[0]
	row.kills = lost[1]
	row.buildings = buildings0 - main.model.get_all_buildings().size()
	row.us = median_us()
	row.hp = keep_hp()
	main.queue_free()
	await frames(2)
	return row


## The stress row: 18 raiders at once on land 5, all sent at the Keep.
func run_stress() -> Dictionary:
	await new_game()
	for i in 5:
		main.growth.grow_next(false)
	build_town()
	var keep: int = main.territory.keep_id()
	spawn_defence()
	var buildings0: int = main.model.get_all_buildings().size()
	main.raids.faction_state.next_in = 1e9   # no normal raid joins the 18
	var source: Dictionary = main.caves.raid_source
	var tiles: Array[Vector2i] = main.army.free_tiles_near(source.tile, STRESS_N, [], null, 600, true)
	var n := mini(STRESS_N, tiles.size())
	for i in n:
		main.army.spawn(str(main.raids.hostile.get("unit", "burrowling")), tiles[i],
			{"raid": keep, "raid_home": tiles[i], "raid_cave": str(source.id),
			"raid_state": "march", "raid_stuck": 0.0, "order": "raid"})
	var row := {"land": "5 stress", "size": main.model.bounds.size, "caves": main.caves.caves.size(),
		"sizes": [n], "survived": 0, "soldiers": 0, "buildings": 0, "us": 0.0, "peak": 0,
		"targets": ["Keep (%d)" % n], "resolved": [], "camps": camp_count(), "hidden": 0,
		"b0": buildings0, "kills": 0, "hp": ""}
	var t0 := t
	while t - t0 < STRESS_CAP:
		step()
		row.peak = maxi(row.peak, raider_count())
		if raider_count() == 0:
			break
		if main.model.get_building(keep).is_empty():
			break
	row.soldiers = lost[0]
	row.kills = lost[1]
	row.buildings = buildings0 - main.model.get_all_buildings().size()
	row.us = median_us()
	row.hp = keep_hp()
	main.queue_free()
	await frames(2)
	return row


func print_row(r: Dictionary, label: String, raid_survived := true) -> void:
	var sizes := ", ".join(r.sizes.map(func(n): return str(n)))
	print("| %s | %dx%d | %s | %s | %d | %d | %s | %.0f |" % [label, r.size.x, r.size.y, sizes,
		("%d/3" % r.survived) if raid_survived else "-", r.soldiers, r.buildings, r.hp, r.us])


func print_detail(r: Dictionary) -> void:
	print("    land %s: %dx%d, caves %d, camps %d%s, buildings %d, went for %s, raids over after %s s, peak %d raiders, everyone killed on the other side %d, Keep %s" % [
		str(r.land), r.size.x, r.size.y, r.caves, r.camps,
		(" (%d treated as cleared)" % r.hidden) if r.hidden > 0 else "",
		r.b0, ", ".join(r.targets),
		", ".join(r.resolved.map(func(s): return "%.1f" % s)) if not r.resolved.is_empty() else "-",
		r.peak, r.kills, r.hp])


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	Village.forced = 1   # the real game: camps exist and growth is meant to happen
	print("| Land | Size | Raiders per raid | Survived | Soldiers lost | Buildings lost | Keep HP | us/tick with raiders |")
	print("|---|---|---|---|---|---|---|---|")
	for k in 6:
		var a: Dictionary = await run_land(k, false)
		print_row(a, "%d as today" % k)
		print_detail(a)
		var b: Dictionary = await run_land(k, true)
		print_row(b, "%d raid on town" % k)
		print_detail(b)
	var s: Dictionary = await run_stress()
	print_row(s, "5 stress", false)
	print_detail(s)
	print("burrow sim: done")
	Village.forced = -1
	quit(0)
