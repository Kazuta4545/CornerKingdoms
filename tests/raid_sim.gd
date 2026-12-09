extends "res://tests/test_base.gd"
## Raid simulation on a real town (simulated time, real rules): the
## balance_sim opening (Keep, houses, farm, woodcutters, quarry, Barracks),
## Mossy Hollow cleared, then a party dies in Hollow Crypt -> 3 raiders climb
## out and march on the nearest building. The town's 6 soldiers (3 Shieldmen,
## 3 Archers) wait by the Keep and run to defend once a raider is inside the
## town (within DEFEND tiles of the Keep). Prints a timeline and the damage.
##   godot --headless --path . -s res://tests/raid_sim.gd [-- --techs=masonry,repair_crews] [--no-defence]
## PASS = a raid really hit the town (a building took damage).

const DT := 0.1
const DEFEND := 14.0
const LIMIT := 300.0

var main: Node
var t := 0.0


func tick() -> void:
	main.economy.tick(DT)
	main.barracks.tick(DT)
	main.caves.tick(DT)
	main.raids.tick(DT)
	main.army.step(DT)
	main.building_hp.tick(DT)
	if main.get("research"):
		main.research.tick(DT)
	t += DT


func note(s: String) -> void:
	print("%5.1f s  %s" % [t, s])


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	main = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.dungeons.set_process(false)
	var techs: PackedStringArray = []
	var defend := true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--techs="):
			techs = a.substr(8).split(",", false)
		if a == "--no-defence":
			defend = false
	var e: Economy = main.economy
	var cat: BuildingCatalog = main.catalog
	for r in ["food", "wood", "stone", "gold"]:
		e.resources.add(r, 100)
	var build := [["keep", Vector2i(22, 38)], ["house", Vector2i(19, 37)], ["storehouse", Vector2i(21, 42)],
		["woodcutter", Vector2i(22, 42)], ["farm", Vector2i(26, 35)], ["woodcutter", Vector2i(20, 42)],
		["quarry", Vector2i(18, 41)], ["house", Vector2i(19, 34)], ["barracks", Vector2i(26, 41)],
		["house", Vector2i(28, 37)]]
	for step in build:
		var guard := 0
		while e.try_place(cat.get_type(step[0]), step[1]) != "" and guard < 6000:
			tick()
			guard += 1
	clear_cave(main, "hollow")
	for tech in techs:
		if main.get("research"):
			main.research.complete(tech)
			note("tech done: " + tech)
	var keep_c := Vector2(23.5, 19.5)
	var soldiers := []
	for k in ["melee", "ranged"]:
		soldiers += main.army.spawn_party(k, 3, Vector2i(24, 45))
	note("town ready: %d buildings, %d soldiers by the Keep" % [main.model.get_all_buildings().size(), soldiers.size()])
	# A party of 3 dies in Hollow Crypt.
	var cave: Dictionary = main.caves.get_cave("hollow")
	for i in 3:
		var u: Dictionary = main.army.spawn("melee", main.dungeons.mouth_of(cave) + Vector2i(i - 1, 1), {"party": 900})
		main.dungeons._go_down(u, cave)
	var w: Node2D = main.dungeons.worlds["hollow"]
	for u in w.army.soldiers():
		w.army.kill(u)
	note("party wiped in %s (run failed): raid in %ds" % [w.title, int(main.raids.delay)])
	t = 0.0
	while main.raids.raiders().is_empty() and t < 30.0:
		tick()
	var rs: Array = main.raids.raiders()
	var target: int = rs[0].raid if not rs.is_empty() else 0
	var info: Dictionary = main.model.get_building(target)
	var bh = main.building_hp
	var max_hp: int = bh.max_of(target)
	note("%d raiders out (%s) -> target %s #%d (%d HP)" % [rs.size(), ", ".join(rs.map(func(u): return u.kind)),
		info.get("type", "?"), target, max_hp])
	var lowest := max_hp
	var first_hit := -1.0
	var defended := false
	var lost := [0, 0]
	main.army.unit_died.connect(func(u): lost[0 if u.side == "player" else 1] += 1)
	var start := t
	while t - start < LIMIT:
		tick()
		var alive: Array = main.raids.raiders()
		if bh.has_hp(target):
			var hp: int = bh.hp_of(target)
			if hp < max_hp and first_hit < 0.0:
				first_hit = t
				note("first hit on the %s" % info.type)
			lowest = mini(lowest, hp)
		if defend and not defended and alive.any(func(u): return u.pos.distance_to(keep_c * 16.0) <= DEFEND * 16.0):
			defended = true
			var live := soldiers.filter(func(s): return main.army.is_alive(s.uid))
			for s in live:
				main.army.order_attack([s], alive[0])
			note("raiders in town: %d soldiers run to defend" % live.size())
		if defended:
			for s in soldiers:
				if main.army.is_alive(s.uid) and s.order == "idle" and not alive.is_empty():
					main.army.order_attack([s], alive[0])
		if alive.is_empty() and (not bh.has_hp(target) or bh.hp_of(target) >= max_hp):
			break
	var destroyed: bool = main.model.get_building(target).is_empty()
	if destroyed:
		note("%s DESTROYED" % info.type)
	else:
		note("%s survived: lowest %d/%d, now %d/%d" % [info.type, lowest, max_hp, bh.hp_of(target), max_hp])
	var dmg := max_hp - (0 if destroyed else lowest)
	note("damage to the target: %d HP (%d%% of its %d)" % [dmg, roundi(100.0 * dmg / max_hp), max_hp])
	note("raiders killed %d, soldiers lost %d, raiders left alive %d" % [lost[1], lost[0], main.raids.raiders().size()])
	var hit := first_hit >= 0.0
	print("raid sim: %s" % ("PASS" if hit else "FAIL"))
	quit(0 if hit else 1)
