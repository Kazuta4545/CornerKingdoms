extends Node
## Revenge raids (raids + biomes chat). A dungeon run that ends WITHOUT the
## boss dying (everyone died, or everyone left) angers that cave: after
## `delay` seconds, `count` enemies climb out next to it and march on ONE
## building of the town. Numbers in data/raids.json.
##
## Who: picked at random (seeded with cave id + run number, so the same game
##   gives the same raiders) from that dungeon's units that aren't the boss or
##   the door (skeleton, bone caller), with the dungeon's CURRENT level stats.
##   They are side "enemy" in the town army, so the difficulty slider scales
##   them like every other enemy.
## Target: the destructible building (has "hp") nearest to the cave mouth,
##   centre to centre in a straight line, lowest id on a tie; the Keep only
##   when nothing else is left. Chosen when they climb out.
## How they act (army.gd, units with a "raid" field): walk to the target and
##   hit it; fight a soldier who hits them or comes within `notice` tiles,
##   until he dies or gets 3 tiles past their aggro range; then carry on. When
##   the target is gone they walk back to the cave and go down (removed, no
##   death, no reward). No leash: caves are solid terrain, so they can never
##   enter a cave, and only soldiers ever enter dungeons.
## Warning: status line "3 skeletons climb out of Hollow Crypt!" + horn; the
##   minimap blinks raiders. Lookouts (tech): a warning as soon as the run
##   fails and the cave blinks on the minimap during the countdown.
## Pausing stops the countdown (pausable node) and the raiders (army).

signal raid_warned(cave: Dictionary, seconds: float)
signal raid_started(cave: Dictionary, units: Array)

const DEFAULT_PATH := "res://data/raids.json"

var main: Node                  ## main.gd (messages, sounds)
## The city these raids hit (town.gd; main itself if unset).
var town
var data: Dictionary = {}
var delay := 8.0
var count := 3
var notice := 2.0
var lookouts := false           ## tech: early warning + minimap countdown marker
## Countdowns: [{"cave", "left", "level", "kinds": [unit ids], "name"}]
var pending: Array = []
## Raider unit types registered in the town army: "skeleton@2" -> def.
var raider_defs: Dictionary = {}
var started := 0                ## raids that climbed out (for tests)


func setup(p_main: Node, path := DEFAULT_PATH) -> void:
	main = p_main
	name = "Raids"
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if d is Dictionary:
		data = d
		delay = float(d.get("delay", delay))
		count = int(d.get("count", count))
		notice = float(d.get("notice", notice))
	if town == null:
		town = main
	town.army.raid_notice = notice


## Status-line news, with the city's name when it is off screen.
func _say(text: String, seconds: float) -> void:
	if town == main:
		main.show_message(text, seconds)
	else:
		town.notify(text, seconds)


## dungeons.gd: run of world `w` ended without the boss dying.
func on_run_failed(w: Node2D) -> void:
	var units: Array = []
	for id in w.data.get("units", {}):
		var u: Dictionary = w.data.units[id]
		if u.get("static", false) or str(id) == "boss" or int(u.get("damage", 0)) <= 0:
			continue
		units.append(str(id))
	units.sort()
	if units.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:raid:%d" % [w.cave_id, w.runs])
	var kinds: Array = []
	for i in count:
		kinds.append(units[rng.randi_range(0, units.size() - 1)])
	var p := {"cave": w.cave_id, "left": delay, "level": w.level, "kinds": kinds, "name": w.title,
		"noun": str(w.data.get("raid_noun", "raiders"))}
	pending.append(p)
	if lookouts:
		_say("Lookouts: %s stirs! Raid in %ds" % [w.title, ceili(delay)], main.NEWS_SECONDS)
		raid_warned.emit(town.caves.get_cave(w.cave_id), delay)


func _process(delta: float) -> void:
	tick(delta)


## Count down and let raids climb out (tests call this directly).
func tick(delta: float) -> void:
	for p in pending.duplicate():
		p.left -= delta
		if p.left <= 0.0:
			pending.erase(p)
			spawn(p)


## Unit type id for dungeon unit `unit` at `level` (registered in the town army).
func kind_for(cave_id: String, unit: String, level: int) -> String:
	var kid := "%s@%d" % [unit, level]
	if not town.army.defs.has(kid):
		var w: Node2D = town.dungeons.world(cave_id)
		var def: Dictionary = w.scaled_def(unit, level) if w else {}
		def.erase("cave")
		def["raider"] = true
		raider_defs[kid] = def
		town.army.defs[kid] = def
	return kid


## The building raiders from `cave` go for (GridModel.NO_BUILDING = none left).
func pick_target(cave: Dictionary) -> int:
	var mouth := Vector2(town.dungeons.mouth_of(cave)) + Vector2(0.5, 0.5)
	var all: Dictionary = town.model.get_all_buildings()
	var ids := all.keys()
	ids.sort()
	var best := GridModel.NO_BUILDING
	var best_d := INF
	var keep := GridModel.NO_BUILDING
	for id in ids:
		if not town.building_hp.has_hp(id):
			continue
		var info: Dictionary = all[id]
		if town.catalog.get_type(str(info.type)).get("keep", false):
			keep = id
			continue
		var d := (Vector2(info.origin) + Vector2(info.size) / 2.0).distance_to(mouth)
		if d < best_d:
			best_d = d
			best = id
	return best if best != GridModel.NO_BUILDING else keep


func spawn(p: Dictionary) -> Array:
	var cave: Dictionary = town.caves.get_cave(str(p.cave))
	if cave.is_empty():
		return []
	var mouth: Vector2i = town.dungeons.mouth_of(cave)
	var tiles: Array[Vector2i] = town.army.free_tiles_near(mouth, p.kinds.size(), [], null, 600, true)
	var target := pick_target(cave)
	var out := []
	for i in mini(tiles.size(), p.kinds.size()):
		var kid := kind_for(str(p.cave), str(p.kinds[i]), int(p.level))
		var u: Dictionary = town.army.spawn(kid, tiles[i], {"raid": target, "raid_home": mouth,
			"raid_cave": str(p.cave), "order": "raid", "raid_state": "march" if target != 0 else "leave"})
		out.append(u)
	started += 1
	if town == main or town.viewed:
		main.sfx.play("raid_horn", Vector2(mouth * 16))
	else:
		main.sfx.play("raid_horn")   # a Settlement off screen: heard everywhere
	_say("%d %s climb out of %s!" % [out.size(), p.noun, p.name], main.NEWS_SECONDS)
	raid_started.emit(cave, out)
	return out


## Raiders alive in the town.
func raiders() -> Array:
	return town.army.units.filter(func(u): return u.has("raid"))


func save_state() -> Dictionary:
	return {"pending": pending.duplicate(true), "defs": raider_defs.duplicate(true), "started": started}


## Put countdowns back and re-register raider stats BEFORE the army loads its
## units (a saved raider's kind must exist in the town army).
func load_state(s: Dictionary) -> void:
	pending = Array(s.get("pending", [])).duplicate(true)
	started = int(s.get("started", 0))
	raider_defs = Dictionary(s.get("defs", {})).duplicate(true)
	for kid in raider_defs:
		town.army.defs[kid] = raider_defs[kid]
