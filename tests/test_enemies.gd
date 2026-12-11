extends "res://tests/test_base.gd"
## Enemy overhaul, stage E2: the Ironjaw Clan's orcs (warrior and archer) raid
## the town, zombies guard the caves, skeletons are quick and fragile, and the
## neutral camps are orc camps. Every player-facing name follows. Old saves that
## hold a Burrowling come back as the unit that does that job now.
## Run: godot --headless --path . -s res://tests/test_enemies.gd

const ArmyScript := preload("res://scripts/army.gd")
const BuildingHpScript := preload("res://scripts/building_hp.gd")
const BotsScript := preload("res://scripts/bots.gd")
const Village := preload("res://scripts/village.gd")
const PATH := "user://test_enemies.cfg"
const FIX := "res://tests/fixtures/"
const OLD_NAMES := ["burrowling", "northbarrow", "north burrow"]
## E2's orc archer as a stand-in kind for the checks about the code rule alone:
## a soldier's range of 4.5 tiles, and only 1.5 to hit a building or a wall.
const ARCHER := {"name": "Test orc archer", "side": "enemy", "hp": 8, "damage": 3,
	"range": 4.5, "cooldown": 1.8, "speed": 18, "aggro": 5.5, "projectile": "arrow",
	"projectile_speed": 100, "building_range": 1.5}

var units_data: Dictionary
var village_data: Dictionary
var dungeon_data: Dictionary
var model: GridModel
var catalog: BuildingCatalog
var army


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_achievements.json"))
	units_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/units.json"))
	village_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/village.json"))
	dungeon_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/dungeons.json"))
	await _test_archer_wall()
	await _test_archer_soldier()
	await _test_archer_no_route()
	BotsScript.set_level("intermediate")
	finish("enemy overhaul tests")


# --- Helpers ---------------------------------------------------------------------

## A bare 20 x 16 town world with walls on (no main scene), as
## tests/test_wall_archers_safe.gd builds one.
func rig(walls := true) -> void:
	model = GridModel.new(20, 16)
	catalog = BuildingCatalog.load_from("res://data/buildings.json")
	army = ArmyScript.new()
	army.setup(model, catalog)
	army.animate = false
	army.walls_enabled = walls
	army.building_hp = BuildingHpScript.new(model, catalog)
	army.defs["test_archer"] = ARCHER.duplicate(true)
	# The camp guard types come from village.json (camps.gd registers them).
	var camp_units: Dictionary = village_data.camps.units
	for id in camp_units:
		army.defs[str(id)] = Dictionary(camp_units[id]).duplicate(true)


func walk(seconds: float) -> int:
	var n := 0
	while n < int(seconds / 0.05):
		army.step(0.05)
		n += 1
	return n


## A closed 1-tile wall ring (7..12 x 5..10) with a House inside it.
func ring(house_at := Vector2i(9, 7)) -> int:
	var house: int = model.place("house", house_at, Vector2i(2, 2))
	for x in range(7, 13):
		model.place("wall", Vector2i(x, 5), Vector2i(1, 1))
		model.place("wall", Vector2i(x, 10), Vector2i(1, 1))
	for y in range(6, 10):
		model.place("wall", Vector2i(7, y), Vector2i(1, 1))
		model.place("wall", Vector2i(12, y), Vector2i(1, 1))
	return house


func raider(kind: String, at: Vector2i, target: int) -> Dictionary:
	return army.spawn(kind, at, {"raid": target, "raid_home": at, "raid_cave": "north_burrow",
		"raid_state": "march", "raid_stuck": 0.0, "order": "raid", "scan": 999.0})


# --- the archer raider --------------------------------------------------------------

## The archer shoots a soldier from 4.5 tiles, but a building or a wall only
## from 1.5: from outside a closed ring it walks up and breaks the wall instead
## of shooting the House through it.
func _test_archer_wall() -> void:
	rig()
	var house: int = ring()
	var at := Vector2i(15, 7)
	var archer: Dictionary = raider("test_archer", at, house)
	check(army.building_distance(archer.pos, model.get_building(house)) <= 4.5 * 16.0,
		"the archer starts out with the House in its soldier range (%.0f px)"
		% army.building_distance(archer.pos, model.get_building(house)))
	var house_hp: int = army.building_hp.hp_of(house)
	walk(8.0)   # it decides (1.2 s), walks up and shoots: the wall lasts 35 HP
	var walls_hit := 0
	for id in model.get_all_buildings():
		var info: Dictionary = model.get_building(id)
		if str(info.type) == "wall" and army.building_hp.hp_of(id) < army.building_hp.max_of(id):
			walls_hit += 1
	check(army.building_hp.hp_of(house) == house_hp,
		"an archer raider outside a closed wall ring never hits the House inside it (%d/%d)"
		% [army.building_hp.hp_of(house), house_hp])
	check(walls_hit > 0, "it breaks the wall in its way instead (%d section(s) hit)" % walls_hit)
	check(int(archer.raid) != house, "its target became the wall section it can reach")


func _test_archer_soldier() -> void:
	rig()
	var soldier: Dictionary = army.spawn("melee", Vector2i(10, 5))
	var at := Vector2i(6, 5)
	var archer: Dictionary = raider("test_archer", at, 0)
	check(archer.pos.distance_to(soldier.pos) >= 4.0 * 16.0 - 1.0,
		"the soldier stands four tiles off (%d px)" % int(archer.pos.distance_to(soldier.pos)))
	archer.order = "attack"
	archer.target = soldier.uid
	var hp0: int = int(soldier.hp)
	walk(4.0)
	check(int(soldier.hp) < hp0, "an archer raider shoots a soldier four tiles away (%d -> %d)"
		% [hp0, int(soldier.hp)])


## The House cannot be walked to: the raider gives up and leaves, and the game
## keeps running (tests/test_army_route.gd's freeze).
func _test_archer_no_route() -> void:
	rig(false)   # walls are off: the ring is an obstacle, not a siege
	var house: int = ring()
	var archer: Dictionary = raider("test_archer", Vector2i(15, 7), house)
	var steps := walk(20.0)   # would never come back if the no-route search froze
	check(steps == 400, "20 s of an archer raider with no route to its target: %d steps ran" % steps)
	var left: bool = str(archer.get("raid_state", "")) == "leave" or army.get_unit(int(archer.uid)).is_empty()
	check(left, "it gives up and leaves instead of waiting forever (%s)" % str(archer.get("raid_state", "gone")))
	check(army.building_hp.hp_of(house) == army.building_hp.max_of(house), "and the House it cannot reach is untouched")
