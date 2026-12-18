extends Node2D
## Map objects (raids + biomes chat): rocks, crates, barrels and doors placed
## by the map file ("objects": [{type, tile}]). Numbers in data/objects.json.
##
## Each object's tile is solid "object" terrain (nobody walks or builds there)
## and it is also a still, "neutral" unit in the town army (like the dungeon
## door): it has HP and an HP bar (only while hurt), soldiers break it with a
## right click, nothing attacks it on its own, enemies ignore it and the
## difficulty slider doesn't touch it. When it breaks: the terrain clears,
## paths re-open, its reward (if any) is paid up to the storage cap, sound
## "object_break" and a status line.
## Two phases: place_terrain() before the army builds its nav grid, then
## spawn_units() once the army has loaded its unit data.

signal broken(obj: Dictionary, paid: Dictionary)

const DEFAULT_PATH := "res://data/objects.json"
const TILE := 16
const DIR := "res://assets/sprites/objects/"
const Tex := preload("res://scripts/tex_cache.gd")

var model: GridModel
var army: Node2D
var economy: Economy
var defs: Dictionary = {}       ## type -> {name, hp, reward}
## [{"index", "type", "tile", "uid", "broken"}] in map order.
var objects: Array = []
var _last_state := ""


func _init() -> void:
	name = "MapObjects"
	var d = JSON.parse_string(FileAccess.get_file_as_string(DEFAULT_PATH))
	defs = d.get("objects", {}) if d is Dictionary else {}


## Mark every object tile as solid terrain (call before army.setup()).
func place_terrain(p_model: GridModel, list: Array) -> void:
	model = p_model
	for o in list:
		var t := Vector2i(int(o.tile[0]), int(o.tile[1]))
		var type := str(o.get("type", ""))
		if not defs.has(type) or not model.is_free(t):
			push_warning("objects: skipped %s at %s" % [type, t])
			continue
		model.set_terrain(t, "object")
		objects.append({"index": objects.size(), "type": type, "tile": t, "uid": 0, "broken": false})


## Register the unit types of the objects on this map (only those, so a map
## without objects leaves the army's data as it was) and spawn one still unit
## per object.
func spawn_units(p_army: Node2D, p_economy: Economy) -> void:
	army = p_army
	economy = p_economy
	_spawn(objects)
	army.unit_died.connect(_on_unit_died)
	queue_redraw()


func _spawn(list: Array) -> void:
	for o in list:
		var type := str(o.type)
		if not army.defs.has("obj_" + type):
			var d: Dictionary = defs[type]
			army.defs["obj_" + type] = {"name": str(d.get("name", type)), "side": "neutral",
				"hp": int(d.get("hp", 10)), "damage": 0, "range": 0, "cooldown": 1, "speed": 0, "aggro": 0,
				"static": true, "sprite": "", "bar_y": -10, "hit_sound": str(d.get("hit_sound", "door_hit")),
				"death_sound": "object_break"}
	for o in list:
		o.uid = army.spawn("obj_" + str(o.type), o.tile, {"object": o.index, "home": o.tile}).uid


## Map growth: the objects of a new step of land ([{type, tile}]), numbered
## after the ones already there (so saved indices stay valid). Their terrain
## goes down quietly; each gets its still unit. Returns how many were added.
func add_objects(list: Array) -> int:
	var added: Array = []
	for o in list:
		var t := Vector2i(int(o.tile[0]), int(o.tile[1]))
		var type := str(o.get("type", ""))
		if not defs.has(type) or not model.is_free(t):
			push_warning("objects: skipped %s at %s" % [type, t])
			continue
		model.set_terrain(t, "object", true)
		var obj := {"index": objects.size(), "type": type, "tile": t, "uid": 0, "broken": false}
		objects.append(obj)
		added.append(obj)
	if army:
		_spawn(added)
	queue_redraw()
	return added.size()


func _on_unit_died(u: Dictionary) -> void:
	if not u.has("object"):
		return
	var o: Dictionary = objects[int(u.object)]
	if o.broken:
		return   # already paid
	_break(o)
	var paid := {}
	var reward: Dictionary = defs.get(o.type, {}).get("reward", {})
	for r in reward:
		paid[str(r)] = floori(economy.resources.add(str(r), float(reward[r]))) if economy else 0
	broken.emit(o, paid)


func _break(o: Dictionary) -> void:
	o.broken = true
	model.set_terrain(o.tile, "")
	army.update_cells([o.tile])   # only its tile opens (growing map chat: no full rebuild)
	queue_redraw()


func alive() -> Array:
	return objects.filter(func(o): return not o.broken)


func object_at(t: Vector2i) -> Dictionary:
	for o in objects:
		if not o.broken and o.tile == t:
			return o
	return {}


## Indices of broken objects (the living ones are saved with the army).
func save_state() -> Array:
	return objects.filter(func(o): return o.broken).map(func(o): return o.index)


func load_state(list: Array) -> void:
	# The army's units were just replaced by the saved ones: find each object's
	# unit by its "object" field rather than trusting the uid from spawn order.
	for u in army.units:
		if u.has("object") and int(u.object) >= 0 and int(u.object) < objects.size():
			objects[int(u.object)].uid = u.uid
	var any := false
	for i in list:
		var idx := int(i)
		if idx >= 0 and idx < objects.size() and not objects[idx].broken:
			objects[idx].broken = true
			model.set_terrain(objects[idx].tile, "")
			any = true
	if any:
		army.rebuild_nav_full()
	queue_redraw()


func _process(_delta: float) -> void:
	if objects.is_empty() or army == null:
		return
	var s := ""
	for o in objects:
		if not o.broken:
			var u: Dictionary = army.get_unit(o.uid)
			s += "%d:%d:%d," % [o.index, u.get("hp", 0), u.get("flash", 0)]
	if s != _last_state:
		_last_state = s
		queue_redraw()


func _draw() -> void:
	for o in objects:
		if o.broken:
			continue
		var u: Dictionary = army.get_unit(o.uid) if army else {}
		var f := "0"
		if not u.is_empty() and u.get("flash", 0) > 0:
			f = "w"
		elif not u.is_empty() and u.hp * 2 < u.max_hp:
			f = "1"
		var tex := Tex.tex(DIR + "%s_%s.png" % [o.type, f])
		var at: Vector2 = Vector2(o.tile * TILE)
		if not u.is_empty():
			at += army.kick_offset(u)
		if tex:
			draw_texture(tex, at)
		else:
			draw_rect(Rect2(at + Vector2(2, 2), Vector2(12, 12)), DuskColours.BROWN3)
