extends "res://tests/test_base.gd"
## An attack order on an enemy that cannot be reached must not re-run the A*
## search every single tick. Evidence (2026-12-06 playtest, glacier_teeth): a door
## at (40,10) sealed off cave `berg`; right-clicking an enemy behind it with 13
## soldiers left none moving and took army.step from 0.6 ms to 383 ms a tick,
## because _engage re-planned whenever u.path was empty and a failed/partial
## route leaves it empty - so the search ran 60 times a second per soldier.
## Run: godot --headless --path . -s res://tests/test_attack_unreachable.gd

const ArmyScript := preload("res://scripts/army.gd")

var model: GridModel
var catalog: BuildingCatalog
var army


func rig() -> void:
	model = GridModel.new(20, 14)
	catalog = BuildingCatalog.load_from("res://data/buildings.json")
	army = ArmyScript.new()
	army.setup(model, catalog)
	army.animate = false
	army.walls_enabled = true


## A whole column of water: free ground either side, no route across.
func water_line(x: int) -> void:
	for y in range(0, model.height):
		model.set_terrain(Vector2i(x, y), "water")
	# The army built its A* grids in setup(), before this water existed: without
	# the rebuild the tiles stay walkable and a ground route crosses the lake.
	army.rebuild_nav()


func ticks(n: int, delta := 1.0 / 60.0) -> void:
	for _i in n:
		army.step(delta)


func _initialize() -> void:
	SettingsStore.default_path = "user://test_attack_unreachable.cfg"

	# 1. Unreachable enemy: the search waits REPATH instead of running every tick.
	rig()
	water_line(8)
	var soldier: Dictionary = army.spawn("melee", Vector2i(3, 7))
	var enemy: Dictionary = army.spawn("burrowling", Vector2i(12, 7))
	var enemy_hp: int = int(enemy.hp)
	army.order_attack([soldier], enemy)
	var before: int = army.path_searches
	ticks(120)
	var searches: int = army.path_searches - before
	print("   2.0 s against a sealed target: %d path searches" % searches)
	check(searches <= 6, "a failed route is retried on the REPATH clock, not every tick (%d searches in 2.0 s)" % searches)
	check(army.tile_of(soldier) == Vector2i(3, 7) or army.tile_of(soldier).x <= 7,
		"the soldier stays on its side of the water (%s)" % str(army.tile_of(soldier)))
	# The ground routing walks as close as it can: give it time to reach that
	# tile (about 2.7 s for 4 tiles) before snapshotting it.
	ticks(180)
	var resting: Vector2i = army.tile_of(soldier)
	# Standing at the closest tile its path is empty: the REPATH_FAILED wait
	# must hold there too. Evidence (pacing bot, 2026-12-14, glacier_teeth): the
	# wait only applied while a soldier still had a path, so 42 soldiers at a
	# sealed cave re-planned every tick (25,200 failed plans a game minute, 8 s
	# of wall clock a minute).
	before = army.path_searches
	ticks(120)
	var resting_searches: int = army.path_searches - before
	print("   2.0 s standing at the closest tile: %d path searches" % resting_searches)
	check(resting_searches <= 4, "a soldier with nowhere closer to go waits REPATH_FAILED between plans (%d searches in 2.0 s)" % resting_searches)
	check(army.tile_of(soldier) == resting, "and does not shuffle once it is at the closest tile (%s -> %s)" % [resting, army.tile_of(soldier)])
	check(int(enemy.hp) == enemy_hp, "the sealed enemy is untouched (%d/%d)" % [int(enemy.hp), enemy_hp])

	# 2. A new order after a failure is obeyed at once (repath reset, not stuck).
	rig()
	water_line(8)
	var s2: Dictionary = army.spawn("melee", Vector2i(3, 7))
	var sealed: Dictionary = army.spawn("burrowling", Vector2i(12, 7))
	army.order_attack([s2], sealed)
	ticks(60)
	var stuck_at: Vector2i = army.tile_of(s2)
	var open_enemy: Dictionary = army.spawn("burrowling", Vector2i(5, 3))
	army.order_attack([s2], open_enemy)
	ticks(180)
	check(army.tile_of(s2) != stuck_at, "a fresh order after a failed one moves the soldier at once (%s -> %s)" % [stuck_at, army.tile_of(s2)])
	check(int(open_enemy.hp) < int(open_enemy.max_hp),
		"and it reaches and hits the reachable enemy (%d/%d)" % [int(open_enemy.hp), int(open_enemy.max_hp)])

	# 3. A reachable order is unaffected: it closes and hits within a few seconds.
	rig()
	var s3: Dictionary = army.spawn("melee", Vector2i(3, 7))
	var near: Dictionary = army.spawn("burrowling", Vector2i(9, 7))
	army.order_attack([s3], near)
	ticks(6 * 60)
	check(int(near.hp) < int(near.max_hp), "a reachable enemy is still engaged (%d/%d)" % [int(near.hp), int(near.max_hp)])
	check(army.path_searches > 0, "the reachable case still searches for a route (%d)" % army.path_searches)

	finish("attack on an unreachable target")
