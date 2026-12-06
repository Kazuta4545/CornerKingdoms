extends "res://tests/test_base.gd"
## A soldier standing on a standing wall section can't be hit: enemies break
## the section under it first; once it falls the soldier is a normal target.
## Run: godot --headless --path . -s res://tests/test_wall_archers_safe.gd

const ArmyScript := preload("res://scripts/army.gd")
const BuildingHpScript := preload("res://scripts/building_hp.gd")

var model: GridModel
var catalog: BuildingCatalog
var army


## A bare 16x12 town world with walls on (no main scene, no influence ring).
func rig() -> void:
	model = GridModel.new(16, 12)
	catalog = BuildingCatalog.load_from("res://data/buildings.json")
	army = ArmyScript.new()
	army.setup(model, catalog)
	army.animate = false
	army.walls_enabled = true
	army.building_hp = BuildingHpScript.new(model, catalog)
	# A ranged enemy for the "shoots the wall" case (the game has no ranged
	# cave unit yet; the numbers are the archer's own from data/units.json).
	army.defs["test_archer"] = {"name": "Test archer", "side": "enemy", "hp": 10,
		"damage": 2, "range": 4.5, "cooldown": 1.4, "speed": 20, "aggro": 4.0,
		"projectile": "arrow", "projectile_speed": 110}


func wall(c: Vector2i) -> int:
	return model.place("wall", c, Vector2i(1, 1))


func run(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		army.step(0.05)
		t += 0.05


func _initialize() -> void:
	SettingsStore.default_path = "user://test_wall_archers_safe.cfg"

	# 1. A melee enemy reaching the archer hits the section instead.
	rig()
	var wid: int = wall(Vector2i(8, 6))
	check(wid != GridModel.NO_BUILDING and army.building_hp.max_of(wid) == 35,
		"a wall section stands with 35 HP")
	var archer: Dictionary = army.spawn("ranged", Vector2i(8, 6), {"elevated": true})
	var foe: Dictionary = army.spawn("burrowling", Vector2i(8, 4))
	check(archer.elevated and army.wall_at(army.tile_of(archer)), "the archer stands on the wall")
	run(8.0)
	check(int(archer.hp) == int(archer.max_hp),
		"melee enemy next to the wall: the archer takes 0 damage (%d/%d)" % [int(archer.hp), int(archer.max_hp)])
	check(army.building_hp.hp_of(wid) < 35,
		"melee enemy next to the wall: the wall's HP goes down (%d/35)" % army.building_hp.hp_of(wid))

	# 2. A ranged enemy shoots the section, not the archer.
	rig()
	var wid2: int = wall(Vector2i(8, 6))
	var archer2: Dictionary = army.spawn("ranged", Vector2i(8, 6), {"elevated": true})
	var shooter: Dictionary = army.spawn("test_archer", Vector2i(11, 6))
	run(8.0)
	check(int(archer2.hp) == int(archer2.max_hp),
		"ranged enemy: the archer takes 0 damage (%d/%d)" % [int(archer2.hp), int(archer2.max_hp)])
	check(army.building_hp.hp_of(wid2) < 35,
		"ranged enemy: the wall's HP goes down (%d/35)" % army.building_hp.hp_of(wid2))
	check(army.building_hp.hp_of(wid2) <= 35 - 4,
		"the shots really land on the wall (%d HP left)" % army.building_hp.hp_of(wid2))

	# 3. Every enemy hit on a wall-top soldier goes to the section.
	rig()
	var wid3: int = wall(Vector2i(8, 6))
	var archer3: Dictionary = army.spawn("ranged", Vector2i(8, 6), {"elevated": true})
	var foe3: Dictionary = army.spawn("burrowling", Vector2i(8, 4))
	var hp3: int = army.building_hp.hp_of(wid3)
	army.damage(archer3, 3, foe3)
	check(int(archer3.hp) == int(archer3.max_hp), "a direct enemy hit costs the archer nothing")
	check(army.building_hp.hp_of(wid3) == hp3 - 3,
		"the same hit lands on the wall section (%d -> %d)" % [hp3, army.building_hp.hp_of(wid3)])

	# 4. The section falls: the soldier is on the ground and can be hit.
	rig()
	var wid4: int = wall(Vector2i(8, 6))
	var archer4: Dictionary = army.spawn("ranged", Vector2i(8, 6), {"elevated": true})
	var foe4: Dictionary = army.spawn("burrowling", Vector2i(8, 4))
	army._hit_building(wid4, 1000, foe4)
	check(model.get_building(wid4).is_empty() and not army.wall_at(Vector2i(8, 6)),
		"the wall section is destroyed")
	check(not archer4.elevated and army.tile_of(archer4) == Vector2i(8, 6),
		"the soldier drops to the ground where the section stood")
	var hp4: int = int(archer4.hp)
	army.damage(archer4, 2, foe4)
	check(int(archer4.hp) == hp4 - 2, "without a wall the soldier is hit as before")

	# 5. Open ground is unchanged.
	rig()
	var ground: Dictionary = army.spawn("melee", Vector2i(8, 6))
	var foe5: Dictionary = army.spawn("burrowling", Vector2i(8, 4))
	run(4.0)
	check(int(ground.hp) < int(ground.max_hp),
		"a soldier on open ground is hit as before (%d/%d)" % [int(ground.hp), int(ground.max_hp)])

	# 6. No way to the section: the enemy picks another target, never stalls.
	rig()
	var middle := Vector2i(8, 6)
	var wid6: int = wall(middle)
	# A solid 3x3 block: the section under the archer cannot be reached or
	# shot from any free tile, so the enemy must choose another target.
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx != 0 or dy != 0:
				wall(middle + Vector2i(dx, dy))
	var archer6: Dictionary = army.spawn("ranged", middle, {"elevated": true})
	var other: Dictionary = army.spawn("melee", Vector2i(12, 10))
	var foe6: Dictionary = army.spawn("burrowling", Vector2i(10, 7))
	check(archer6.elevated and army.shelter_of(archer6) == wid6, "the archer is on the block's section")
	run(0.5)
	check(int(foe6.target) == int(other.uid),
		"an enemy with no way to the wall section targets the soldier on the ground instead")
	run(2.0)
	check(int(other.hp) < int(other.max_hp),
		"and it hits that soldier: no standing still (%d/%d)" % [int(other.hp), int(other.max_hp)])
	check(army.building_hp.hp_of(wid6) == 35, "the out-of-reach section is untouched")

	# 7. Save/load mid-siege: nothing new is stored, the shelter still holds.
	rig()
	var wid7: int = wall(Vector2i(8, 6))
	var archer7: Dictionary = army.spawn("ranged", Vector2i(8, 6), {"elevated": true})
	var foe7: Dictionary = army.spawn("burrowling", Vector2i(8, 4))
	run(2.0)
	var saved: Dictionary = army.save_state()
	var army2 = ArmyScript.new()
	army2.setup(model, catalog)
	army2.animate = false
	army2.walls_enabled = true
	army2.building_hp = army.building_hp
	army2.load_state(saved)
	var fighters: Array = army2.units.filter(func(u): return u.side == "player")
	check(fighters.size() == 1, "the save holds the one soldier")
	if fighters.size() == 1:
		var a2: Dictionary = fighters[0]
		check(bool(a2.elevated) and army2.wall_at(army2.tile_of(a2)),
			"a save made mid-siege keeps the soldier on its section")
		var foe2: Dictionary = army2.units.filter(func(u): return u.side == "enemy")[0]
		var hp7: int = army2.building_hp.hp_of(wid7)
		army2.damage(a2, 2, foe2)
		check(int(a2.hp) == int(a2.max_hp) and army2.building_hp.hp_of(wid7) == hp7 - 2,
			"after the load the wall still takes the enemy's hits")

	finish("wall archers safe tests")
