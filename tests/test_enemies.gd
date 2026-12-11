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
	_test_new_defs()
	await _test_archer_wall()
	await _test_archer_soldier()
	await _test_archer_no_route()
	await _test_raid_mix()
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


## The named fields of a unit definition, one check each.
func same(label: String, def: Dictionary, want: Dictionary) -> void:
	for key in want:
		var w = want[key]
		if w is String:
			check(str(def.get(key, "<missing>")) == w,
				"%s: %s is '%s' (got '%s')" % [label, key, w, str(def.get(key, "<missing>"))])
		else:
			check(is_equal_approx(float(def.get(key, -999.0)), float(w)),
				"%s: %s is %s (got %s)" % [label, key, str(w), str(def.get(key, "<missing>"))])


func _kinds(units: Array) -> Array:
	return units.map(func(u): return str(u.kind))


# --- the new unit types -------------------------------------------------------------

func _test_new_defs() -> void:
	rig()
	var d: Dictionary = army.defs
	same("Orc Warrior", d.get("orc", {}), {"name": "Orc Warrior", "side": "enemy", "hp": 12, "damage": 4,
		"range": 1.5, "cooldown": 1.4, "speed": 18, "aggro": 4.0, "sprite": "orc"})
	same("Orc Archer", d.get("orc_archer", {}), {"name": "Orc Archer", "side": "enemy", "hp": 8, "damage": 3,
		"range": 4.5, "cooldown": 1.8, "speed": 18, "aggro": 5.5, "sprite": "orc_archer",
		"projectile": "arrow", "projectile_speed": 100, "building_range": 1.5})
	same("Zombie", d.get("zombie", {}), {"name": "Zombie", "side": "enemy", "hp": 18, "damage": 2,
		"range": 1.5, "cooldown": 1.4, "speed": 12, "aggro": 4.0, "sprite": "zombie"})
	# Every sprite the three draw is on disk (frames 0-2 and the flash copy).
	for sprite in ["orc", "orc_archer", "zombie"]:
		var all_there := true
		for f in 3:
			for suffix in ["", "_w"]:
				if not ResourceLoader.exists("res://assets/sprites/units/%s_%d%s.png" % [sprite, f, suffix]):
					all_there = false
		check(all_there, "the %s sprite has frames 0-2 and their flash copies" % sprite)
	# The old kind is still a def (old tests use it as a stand-in), but the game
	# no longer spawns it and its note says so.
	var legacy: Dictionary = d.get("burrowling", {})
	check(not legacy.is_empty() and not str(legacy.get("_note", "")).is_empty(),
		"the Burrowling def stays as a stand-in, with a note saying so")


# --- the archer raider --------------------------------------------------------------

## The archer shoots a soldier from 4.5 tiles, but a building or a wall only
## from 1.5: from outside a closed ring it walks up and breaks the wall instead
## of shooting the House through it.
func _test_archer_wall() -> void:
	rig()
	var house: int = ring()
	var archer: Dictionary = raider("orc_archer", Vector2i(15, 7), house)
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
		"an orc archer raider outside a closed wall ring never hits the House inside it (%d/%d)"
		% [army.building_hp.hp_of(house), house_hp])
	check(walls_hit > 0, "it breaks the wall in its way instead (%d section(s) hit)" % walls_hit)
	check(int(archer.raid) != house, "its target became the wall section it can reach")


func _test_archer_soldier() -> void:
	rig()
	var soldier: Dictionary = army.spawn("melee", Vector2i(10, 5))
	var archer: Dictionary = raider("orc_archer", Vector2i(6, 5), 0)
	check(archer.pos.distance_to(soldier.pos) >= 4.0 * 16.0 - 1.0,
		"the soldier stands four tiles off (%d px)" % int(archer.pos.distance_to(soldier.pos)))
	archer.order = "attack"
	archer.target = soldier.uid
	var hp0: int = int(soldier.hp)
	walk(4.0)
	check(int(soldier.hp) < hp0, "an orc archer raider shoots a soldier four tiles away (%d -> %d)"
		% [hp0, int(soldier.hp)])


## The House cannot be walked to: the raider gives up and leaves, and the game
## keeps running (tests/test_army_route.gd's freeze).
func _test_archer_no_route() -> void:
	rig(false)   # walls are off: the ring is an obstacle, not a siege
	var house: int = ring()
	var archer: Dictionary = raider("orc_archer", Vector2i(15, 7), house)
	var steps := walk(20.0)   # would never come back if the no-route search froze
	check(steps == 400, "20 s of an orc archer raider with no route to its target: %d steps ran" % steps)
	var left: bool = str(archer.get("raid_state", "")) == "leave" or army.get_unit(int(archer.uid)).is_empty()
	check(left, "it gives up and leaves instead of waiting forever (%s)" % str(archer.get("raid_state", "gone")))
	check(army.building_hp.hp_of(house) == army.building_hp.max_of(house),
		"and the House it cannot reach is untouched")


# --- raids -------------------------------------------------------------------------

## The clan's parties: a party of 3 is two Orc Warriors and an Orc Archer, a
## party of 1 is one Orc Warrior (raider i is units[i % 3]).
func _test_raid_mix() -> void:
	Village.forced = 1
	MapCatalog.pending_new = "meadow"
	var main: Node = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.dungeons.set_process(false)
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.add(r, 1000)
	check(main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 36)) == "", "Keep placed")
	check(str(main.raids.hostile.get("faction", "")) == "Ironjaw Clan",
		"the clan is the Ironjaw Clan (%s)" % str(main.raids.hostile.get("faction", "")))
	check(main.raids.faction_state.name == "Ironjaw Clan",
		"and the running faction says so (%s)" % main.raids.faction_state.name)

	BotsScript.set_level("intermediate")
	main.raids.faction_state.stage = 1
	check(main.raids._faction_party_size() == 3, "an Intermediate party at stage 1 is 3 raiders")
	check(main.raids.send_faction_party(), "the party leaves")
	var three: Array = main.raids.raiders().filter(func(u): return not u.has("raid_from_cave"))
	three.sort_custom(func(a, b): return int(a.uid) < int(b.uid))
	var kinds := _kinds(three)
	check(kinds == ["orc", "orc", "orc_archer"], "a party of 3 is two orc and one orc_archer (%s)" % str(kinds))
	for u in three:
		main.army.remove_unit(u)

	BotsScript.set_level("beginner")
	main.raids.faction_state.stage = 0
	check(main.raids._faction_party_size() == 1, "a Beginner party is 1 raider")
	check(main.raids.send_faction_party(), "that party leaves too")
	var one_kinds := _kinds(main.raids.raiders().filter(func(u): return not u.has("raid_from_cave")))
	check(one_kinds == ["orc"], "a party of 1 is one orc (%s)" % str(one_kinds))

	# A settlement that names only the older single `unit` key still sends it.
	var saved: Dictionary = main.raids.hostile
	var old: Dictionary = saved.duplicate(true)
	old.erase("units")
	old["unit"] = "zombie"
	main.raids.hostile = old
	check(main.raids.faction_party_kinds(2) == ["zombie", "zombie"],
		"a settlement that names only `unit` still sends that kind (%s)" % str(main.raids.faction_party_kinds(2)))
	main.raids.hostile = saved
	BotsScript.set_level("intermediate")
	main.free()
	Village.forced = -1
	await frames(2)
