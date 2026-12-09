extends "res://tests/test_base.gd"
## Idle soldiers defend: a raider marching on a building near an idle soldier is
## attacked without an order, and the soldier walks back to its post after.
## (Jamie, 2026-12-03: "soldiers defend".) Uses its own settings file.
##   godot --headless --path . -s res://tests/test_auto_defend.gd

const PATH := "user://test_auto_defend.cfg"

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = PATH
	await _test_defend()
	await _test_limits()
	main.queue_free()
	await frames(2)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("auto defend tests")


func fresh() -> void:
	if main:
		main.queue_free()
		await frames(2)
	MapCatalog.pending_new = "meadow"
	main = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.dungeons.set_process(false)
	check(main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 36)) == "", "Keep placed")


func raider(at: Vector2i) -> Dictionary:
	return main.army.spawn("burrowling", at, {"raid": main.territory.keep_id(), "raid_home": at,
		"raid_cave": "north_burrow", "raid_state": "march", "raid_stuck": 0.0, "order": "raid"})


func run(seconds: float) -> void:
	for i in int(seconds * 10.0):
		main.army.step(0.1)


func _test_defend() -> void:
	print("idle soldiers defend a raided building")
	await fresh()
	var a = main.army
	check(a.defend_radius == 10.0, "units.json defend_radius is 10 tiles")
	var s: Dictionary = a.spawn("melee", Vector2i(24, 43))
	var r := raider(Vector2i(24, 30))   # 13 tiles from the soldier, 6 from the Keep
	check(s.pos.distance_to(r.pos) > float(a.def_of(s).aggro) * 16.0, "the raider starts outside the soldier's own aggro range")
	run(3.0)
	s = a.get_unit(s.uid)
	check(s.order == "attack" and s.target == r.uid and s.auto, "the idle soldier attacks the raider on its own (order %s)" % s.order)
	for i in 400:
		if not a.is_alive(r.uid):
			break
		run(0.1)
	check(not a.is_alive(r.uid) and a.is_alive(s.uid), "the raider dies, the soldier lives")
	run(20.0)
	s = a.get_unit(s.uid)
	var post: Vector2 = a.center_of(Vector2i(24, 43))
	check(s.pos.distance_to(post) < 24.0 and s.order == "idle", "the soldier is back at its post, idle (%.1f px away, %s)" % [s.pos.distance_to(post), s.order])


func _test_limits() -> void:
	print("limits: far raiders, switch off, explicit orders")
	await fresh()
	var a = main.army
	# A raider on the far side of the map, far from the soldier AND from its target.
	var far: Dictionary = a.spawn("melee", Vector2i(43, 28))
	var r := raider(Vector2i(24, 30))
	run(2.0)
	far = a.get_unit(far.uid)
	check(far.order == "idle", "a soldier 20+ tiles from the raider and its target stays idle (order %s at %s)" % [far.order, str(far.pos)])
	# Switch off.
	var s: Dictionary = a.spawn("melee", Vector2i(24, 43))
	a.defend_radius = 0.0
	run(2.0)
	s = a.get_unit(s.uid)
	check(s.order == "idle", "defend_radius 0 turns it off")
	a.defend_radius = 10.0
	# An explicit move order is never overridden.
	a.order_move([s], Vector2i(24, 50))
	run(1.0)
	s = a.get_unit(s.uid)
	check(s.order == "move", "a soldier on a move order keeps walking (%s)" % s.order)
	# A raider that is leaving is left alone.
	a.kill(r)
	var leaver := raider(Vector2i(24, 40))
	leaver["raid_state"] = "leave"
	var idle: Dictionary = a.spawn("ranged", Vector2i(30, 43))
	a.get_unit(idle.uid).scan = 0.0
	run(0.3)
	idle = a.get_unit(idle.uid)
	check(idle.get("defending", false) == false, "a retreating raider (leave) does not start a defence")
