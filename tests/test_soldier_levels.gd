extends "res://tests/test_base.gd"
## Soldier levels (Black & White 2 style, shared kill XP): every enemy is worth
## XP; the player soldiers that damaged it split that XP by damage dealt when it
## dies (a solo killer gets all of it; the dead get nothing). Ranks from
## data/levels.json give +10% max HP and damage each, on top of the tech-tree
## bonuses, heal by the HP gained, flash white and show chevrons; rank + XP are
## saved; a new soldier is a Recruit with 0 XP. (Jamie, 2026-12-06: "soldiers
## gain levels like Black & White 2. Whoever is involved in a kill gets a share
## of the XP, so fighting solo levels faster but is riskier.")
##   godot --headless --path . -s res://tests/test_soldier_levels.gd

var main: Node
var msgs: Array = []


func new_main() -> Node:
	var m: Node = await super()
	m.army.animate = false
	m.caves.set_process(false)
	m.raids.set_process(false)
	m.dungeons.set_process(false)
	m.set_process(false)
	return m


func _initialize() -> void:
	SettingsStore.default_path = "user://test_soldier_levels.cfg"
	main = await new_main()
	var a = main.army
	for id in main.economy.resources.ids:
		main.economy.resources.stock[id] = 200.0
	main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 38))   # the info line needs a Keep
	# Spawns one unit on a scratch tile far from everything (tests never step
	# the army, so positions only matter for the leash rules).
	var n := 0
	var spot := func() -> Vector2i:
		n += 1
		return Vector2i(6 + n % 30, 30 + floori(n / 30.0))
	test_data(a)
	test_spawn_defaults(a, spot)
	test_solo_kill(a, spot)
	test_two_soldiers_split(a, spot)
	test_dead_before_kill(a, spot)
	test_hostile_camp(a, spot)
	test_thresholds(a, spot)
	test_message(a, spot)
	test_combined_message(a, spot)
	test_heal_and_flash(a, spot)
	test_tech_bonus_multiplies(a, spot)
	test_chevrons(a, spot)
	test_selection_line(a, spot)
	test_save_roundtrip(a, spot)
	test_migration(a, spot)
	await test_dungeon_kills(spot)
	finish("soldier levels tests")


func test_data(a) -> void:
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	check(d is Dictionary, "data/levels.json parses")
	check(a.ranks.size() == 5, "five ranks from data")
	check(str(a.ranks[1].name) == "Soldier" and int(a.ranks[1].xp) == 20, "Soldier at 20 XP")
	check(str(a.ranks[4].name) == "Champion" and int(a.ranks[4].xp) == 300, "Champion at 300 XP")


func test_spawn_defaults(a, spot: Callable) -> void:
	var u: Dictionary = a.spawn("melee", spot.call())
	check(int(u.rank) == 0 and float(u.xp) == 0.0, "a trained soldier is a Recruit with 0 XP")
	check(a.rank_name(u) == "Recruit", "rank name Recruit")
	check(a.max_hp_bonus(u) == 0, "a Recruit gets no rank HP")


func test_solo_kill(a, spot: Callable) -> void:
	var s: Dictionary = a.spawn("ranged", spot.call())
	var e: Dictionary = a.spawn("burrowling", spot.call())
	var want: float = a.xp_value(e)
	a.damage(e, 10, s)
	check(not a.is_alive(e.uid), "the solo killer killed it")
	check(is_equal_approx(float(s.xp), want), "a solo killer gets all of it (%s XP)" % want)
	check(int(s.rank) == 0, "10 XP is still a Recruit")


func test_two_soldiers_split(a, spot: Callable) -> void:
	var s1: Dictionary = a.spawn("melee", spot.call())
	var s2: Dictionary = a.spawn("melee", spot.call())
	var e: Dictionary = a.spawn("burrowling", spot.call())
	a.damage(e, 6, s1)
	a.damage(e, 4, s2)
	check(not a.is_alive(e.uid), "two soldiers killed it")
	check(is_equal_approx(float(s1.xp), 6.0), "6 damage of 10 = 6 XP (%s)" % s1.xp)
	check(is_equal_approx(float(s2.xp), 4.0), "4 damage of 10 = 4 XP (%s)" % s2.xp)


func test_dead_before_kill(a, spot: Callable) -> void:
	var s1: Dictionary = a.spawn("melee", spot.call())
	var s2: Dictionary = a.spawn("melee", spot.call())
	var e: Dictionary = a.spawn("burrowling", spot.call())
	a.damage(e, 5, s1)
	a.kill(s1)   # the first soldier dies before the kill
	a.damage(e, 5, s2)
	check(not a.is_alive(e.uid), "the second soldier killed it")
	check(is_equal_approx(float(s2.xp), 10.0), "the survivor gets the dead soldier's share too (%s)" % s2.xp)


## A neutral camp's guard is worth XP from the FIRST hit (the same hit makes the
## camp hostile); two soldiers split it by damage like any other enemy.
func test_hostile_camp(a, spot: Callable) -> void:
	var old: Callable = a.camp_hostile
	a.camp_hostile = func(id): return id == "c_test"
	var s1: Dictionary = a.spawn("melee", spot.call())
	var s2: Dictionary = a.spawn("melee", spot.call())
	var g: Dictionary = a.spawn("burrowling", spot.call(), {"camp": "c_test"})
	g.side = "neutral"   # a camp guard is neutral until the camp turns hostile
	a.damage(g, 5, s1)
	a.damage(g, 5, s2)
	check(not a.is_alive(g.uid), "the camp guard died")
	check(is_equal_approx(float(s1.xp), 5.0) and is_equal_approx(float(s2.xp), 5.0),
		"both hits count, including the first (which starts the fight): %s + %s" % [s1.xp, s2.xp])
	a.camp_hostile = old


func test_thresholds(a, spot: Callable) -> void:
	var u: Dictionary = a.spawn("melee", spot.call())
	check(a.rank_name(u) == "Recruit", "0 XP = Recruit")
	a.add_xp(u, 20.0)
	check(a.rank_name(u) == "Soldier", "20 XP = Soldier")
	a.add_xp(u, 40.0)
	check(a.rank_name(u) == "Veteran", "60 XP = Veteran")
	a.add_xp(u, 80.0)
	check(a.rank_name(u) == "Elite", "140 XP = Elite")
	a.add_xp(u, 160.0)
	check(a.rank_name(u) == "Champion", "300 XP = Champion")
	check(is_equal_approx(a.xp_next(u), -1.0), "Champion is the top rank (no next)")


func test_message(a, spot: Callable) -> void:
	msgs.clear()
	a.rank_up.connect(func(t): msgs.append(t))
	var u: Dictionary = a.spawn("ranged", spot.call())
	a.add_xp(u, 20.0)
	check(msgs.size() == 1 and str(msgs[0]) == "Archer reached Soldier!", "message text: %s" % str(msgs[0]))


func test_combined_message(a, spot: Callable) -> void:
	msgs.clear()
	var s1: Dictionary = a.spawn("ranged", spot.call())
	var s2: Dictionary = a.spawn("ranged", spot.call())
	a.add_xp(s1, 19.0)
	a.add_xp(s2, 19.0)
	var e: Dictionary = a.spawn("burrowling", spot.call())
	a.damage(e, 5, s1)
	a.damage(e, 5, s2)   # both reach 20 XP in the same kill
	check(int(s1.rank) == 1 and int(s2.rank) == 1, "both archers reached Soldier")
	check(msgs.size() == 1, "one combined message for the tick (got %d)" % msgs.size())
	var text := str(msgs[0]) if not msgs.is_empty() else ""
	check(text.count("reached Soldier!") == 2, "the combined line names both: %s" % text)


func test_heal_and_flash(a, spot: Callable) -> void:
	var u: Dictionary = a.spawn("melee", spot.call())
	u.hp = 3
	var before: int = u.max_hp
	a.add_xp(u, 20.0)
	var gained: int = u.max_hp - before
	check(int(u.rank) == 1, "reached Soldier")
	check(gained > 0, "the rank gave max HP (%d -> %d)" % [before, u.max_hp])
	check(u.hp == 3 + gained, "it heals by the HP gained, not to full (%d/%d)" % [u.hp, u.max_hp])
	check(float(u.rank_flash) > 0.0, "a rank-up flashes")
	a.step(1.0)
	check(float(u.rank_flash) == 0.0, "the flash ends")


func test_tech_bonus_multiplies(a, spot: Callable) -> void:
	a.set_soldier_bonuses({"melee": 4}, 1.0)   # Veterans tech: +4 max HP
	var u: Dictionary = a.spawn("melee", spot.call())
	check(u.max_hp == 16, "tech bonus alone: 12 + 4 = %d" % u.max_hp)
	a.add_xp(u, 60.0)   # Veteran: +20% of the base 12 (rounds to 2)
	check(u.max_hp == 18, "tech + rank add up: 12 + 4 + 2 = %d" % u.max_hp)
	check(a.damage_of(u) == 4, "Veteran damage +20%%: 3 -> %d" % a.damage_of(u))
	a.set_soldier_bonuses({}, 1.0)


func test_chevrons(a, spot: Callable) -> void:
	var u: Dictionary = a.spawn("melee", spot.call())
	check(a.rank_chevrons(u) == 0, "a Recruit shows no chevrons")
	a.add_xp(u, 20.0)
	check(a.rank_chevrons(u) == 1, "Soldier: 1 chevron")
	a.add_xp(u, 40.0)
	check(a.rank_chevrons(u) == 2, "Veteran: 2 chevrons")
	a.add_xp(u, 80.0)
	check(a.rank_chevrons(u) == 3, "Elite: 3 chevrons")
	a.add_xp(u, 160.0)
	check(a.rank_chevrons(u) == 4, "Champion: 4 chevrons")


## The selected-army status line (main.gd) names the army and how to order it.
## (Rank and XP are per soldier, but a soldier is never selected alone now.)
func test_selection_line(a, spot: Callable) -> void:
	var u: Dictionary = a.spawn("ranged", spot.call())
	a.add_xp(u, 25.0)
	var f: Dictionary = main.armies.create("ranged", spot.call(), 1)
	main.armies.select(int(f.id))
	main._message_left = 0.0
	main._show_selection_status()
	var text: String = main.toolbar._status.text
	check(text.contains("Archers") and text.contains("right click moves"),
		"the selected-army line names its kind and count: %s" % text)
	main.armies.disband(int(f.id))
	main.army.kill(u)
	main._message_left = 0.0


func test_save_roundtrip(a, spot: Callable) -> void:
	var u: Dictionary = a.spawn("melee", spot.call())
	a.add_xp(u, 140.0)   # Elite
	var uid: int = u.uid
	var max_hp: int = u.max_hp
	var xp: float = u.xp
	var st: Dictionary = a.save_state()
	a.load_state(st)
	var back: Dictionary = a.get_unit(uid)
	check(not back.is_empty(), "the soldier is back after a load")
	check(int(back.get("rank", -1)) == 3 and is_equal_approx(float(back.get("xp", -1.0)), xp),
		"rank %d and XP %.1f survived the round trip" % [int(back.get("rank", -1)), float(back.get("xp", -1.0))])
	check(int(back.max_hp) == max_hp, "the rank's max HP survives too (%d)" % int(back.max_hp))


func test_migration(a, spot: Callable) -> void:
	var u: Dictionary = a.spawn("ranged", spot.call())
	var uid: int = u.uid
	var st: Dictionary = a.save_state()
	for d in st.units:
		if str(d.get("side", "")) == "player":
			d.erase("rank")
			d.erase("xp")
	a.load_state(st)
	var back: Dictionary = a.get_unit(uid)
	check(not back.is_empty(), "an old file's soldier loads")
	check(int(back.get("rank", -1)) == 0 and float(back.get("xp", -1.0)) == 0.0,
		"an old soldier starts at Recruit with 0 XP")


func test_dungeon_kills(spot: Callable) -> void:
	var w: Node2D = main.dungeons.world("hollow")
	check(w != null, "the Hollow Crypt world is made")
	if w == null:
		return
	w.army.animate = false
	w.set_process(false)
	w.start_run()
	var tiles: Array[Vector2i] = w.army.free_tiles_near(w.stair, 3, [], null, 600, true)
	var ds: Dictionary = w.army.spawn("melee", tiles[0] if not tiles.is_empty() else w.stair + Vector2i(1, 0))
	var sk: Dictionary = {}
	for e in w.army.enemies():
		if not e.get("static", false):
			sk = e
			break
	check(not sk.is_empty(), "the dungeon spawned a skeleton")
	if sk.is_empty():
		return
	var want: float = w.army.xp_value(sk)
	w.army.damage(sk, sk.hp, ds)
	check(not w.army.is_alive(sk.uid), "the soldier killed the skeleton")
	check(is_equal_approx(float(ds.xp), want), "a dungeon kill counts (%s XP, skeleton max HP %d)" % [ds.xp, sk.max_hp])
	# Split rounding on the boss: 23 + 23 + 34 of its 80 HP for 60 XP.
	var boss: Dictionary = {}
	for e in w.army.enemies():
		if str(e.kind) == "boss":
			boss = e
			break
	if not boss.is_empty():
		var s: Array = [w.army.spawn("melee", tiles[0]), w.army.spawn("melee", tiles[0]),
			w.army.spawn("melee", tiles[0])]
		var dmg := [23, 23, 34]
		for i in 3:
			w.army.damage(boss, dmg[i], s[i])
		var total := 0.0
		var tenths := true
		for u in s:
			total += float(u.xp)
			tenths = tenths and is_equal_approx(float(u.xp), snapped(float(u.xp), 0.1))
		check(not w.army.is_alive(boss.uid), "the boss died")
		check(absf(total - 60.0) <= 0.2, "boss XP split by damage, rounded to 0.1 (total %.1f of 60)" % total)
		check(tenths, "every share is a multiple of 0.1")
	# Back to the town army the rank and XP stay.
	var xp: float = ds.xp
	var rank: int = ds.rank
	w.army._select([ds], false)
	main.dungeons.viewing = "hollow"
	var st: String = main.dungeons.status_text()
	check(st.contains("Shieldman") and st.contains("Recruit") and st.contains("/20 XP"),
		"the dungeon's selected-soldier info shows rank and XP: %s" % st)
	main.dungeons.viewing = ""
	w.army.clear_selection()
	w.army.remove_unit(ds)
	main.army.adopt(ds, Vector2i(28, 48))
	check(is_equal_approx(float(ds.xp), xp) and int(ds.rank) == rank,
		"a soldier keeps its rank and XP back in town")
