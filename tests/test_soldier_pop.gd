extends "res://tests/test_base.gd"
## A dead soldier gives its population back (Jamie, 2026-12-06: "when soldiers
## die the pop doesn't reduce so it can't increase back"). Village mode: train
## soldiers at a Barracks, let them die, and the town's Pop, the People panel's
## arrival line and new villagers must follow.
##   godot --headless --path . -s res://tests/test_soldier_pop.gd

const Village := preload("res://scripts/village.gd")

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = "user://test_soldier_pop.cfg"
	Village.forced = 1
	main = await new_main()
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	var e: Economy = main.economy
	for r in ["food", "wood", "stone", "gold"]:
		e.resources.caps.erase(r)
		e.resources.stock[r] = 5000.0
	main.toolbar.set_locked({})
	check(e.try_place(main.catalog.get_type("keep"), Vector2i(22, 18)) == "", "a Keep")
	for step in [["house", Vector2i(19, 17)], ["barracks", Vector2i(26, 18)]]:
		check(e.try_place(main.catalog.get_type(step[0]), step[1]) == "", "place %s" % step[0])
	await frames(3)
	var bid: int = main.model.building_at(Vector2i(26, 18))
	print("start: pop_used %d cap %d pool %d soldiers %d reserved %d | stock '%s'" % [e.pop_used(), e.population_capacity(), e.jobs.pool, e.soldiers, e.reserved, e.stock_text()])
	var before := e.pop_used()
	# train two soldiers and let them finish
	var ids: Array = main.barracks.trainable(bid).map(func(p): return str(p.id))
	main.barracks.enqueue_pull(bid, ids[0], 1, 0)
	main.barracks.enqueue_pull(bid, ids[0], 1, 0)
	for i in 400:
		main.barracks.tick(0.25) if main.barracks.has_method("tick") else null
		await frames(1)
		if main.army.soldier_count() >= 2:
			break
	print("trained: soldiers on map %d | pop_used %d pool %d soldiers %d reserved %d | stock '%s'" % [main.army.soldier_count(), e.pop_used(), e.jobs.pool, e.soldiers, e.reserved, e.stock_text()])
	check(main.army.soldier_count() == 2, "two soldiers trained (%d)" % main.army.soldier_count())
	var with_soldiers := e.pop_used()
	# both die
	for u in main.army.units.filter(func(x): return x.side == "player"):
		main.army.kill(u)
	await frames(3)
	print("dead: soldiers on map %d | pop_used %d pool %d soldiers %d reserved %d | stock '%s' | arrival %s" % [main.army.soldier_count(), e.pop_used(), e.jobs.pool, e.soldiers, e.reserved, e.stock_text(), e.jobs.arrival_status(e)])
	check(e.soldiers == 0, "the economy counts 0 soldiers after both died (%d)" % e.soldiers)
	check(e.pop_used() == with_soldiers - 2, "Pop drops by 2 when the 2 soldiers die (%d -> %d)" % [with_soldiers, e.pop_used()])
	# --- in a dungeon: two go down, the skeletons kill them -----------------------
	var base := e.pop_used()
	main.barracks.enqueue_pull(bid, ids[0], 1, 0)
	main.barracks.enqueue_pull(bid, ids[0], 1, 0)
	for i in 400:
		main.barracks.tick(0.25)
		await frames(1)
		if main.army.soldier_count() >= 2:
			break
	var cave_id := ""
	for c in main.caves.caves:
		if not main.dungeons.def_for(str(c.id)).is_empty():
			cave_id = str(c.id)
			break
	var cave: Dictionary = main.caves.get_cave(cave_id)
	for u in main.army.soldiers():
		main.dungeons._go_down(u, cave)
	await frames(2)
	var w: Node2D = main.dungeons.world(cave_id)
	print("in dungeon: inside %d town %d | pop_used %d soldiers %d" % [w.army.soldier_count(), main.army.soldier_count(), e.pop_used(), e.soldiers])
	check(e.pop_used() == base + 2 and e.soldiers == 2, "soldiers in a dungeon still count (pop %d, soldiers %d)" % [e.pop_used(), e.soldiers])
	var foe: Dictionary = w.army.enemies().filter(func(x): return not x.get("static", false))[0]
	for u in w.army.soldiers():
		w.army.damage(u, 9999, foe)
	await frames(3)
	print("dungeon wiped: inside %d | pop_used %d soldiers %d run_active %s" % [w.army.soldier_count(), e.pop_used(), e.soldiers, w.run_active])
	check(e.soldiers == 0 and e.pop_used() == base, "a party lost in a dungeon gives its pop back (pop %d -> %d, soldiers %d)" % [base + 2, e.pop_used(), e.soldiers])
	# --- after a save and load with a dead party ---------------------------------
	var st: Dictionary = main.save_state() if main.has_method("save_state") else {}
	if not st.is_empty():
		main.apply_save(st)
		await frames(3)
		print("after load: pop_used %d soldiers %d" % [main.economy.pop_used(), main.economy.soldiers])
		check(main.economy.pop_used() == base and main.economy.soldiers == 0, "after a load the dead stay off the Pop (%d, soldiers %d)" % [main.economy.pop_used(), main.economy.soldiers])
	Village.forced = -1
	finish("soldier pop tests")
