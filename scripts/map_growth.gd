extends Node
## Map growth (growing map chat). A game has ONE map that grows: when every
## cave of the current land is cleared (village mode, i.e. the real game),
## the home map grows by one step on all four sides, at most `steps` times
## (data/growth.json): 48x64 -> 72x84 -> 96x104 -> 120x124 -> 144x144 -> 168x164.
##
## Tiles never move: the first map keeps its coordinates and land added on
## the left / top has negative tile numbers (grid_model.gd `bounds`), so every
## building, cave, camp, dungeon and unit stays where it is.
##
## Each step's land comes from land_gen.gd (caves, lakes, rocks, map objects)
## plus camps.gd (one camp where it fits) and is SAVED as it is (save version
## 8, key "growth"; the camps in the city's camp list). A load replays the
## saved steps before the buildings go back, so it never depends on the
## generator and a building on new land always fits. Games without village
## mode (old suites and sims) never grow; a saved growth is applied in any mode.

signal grown(level: int)

const DATA_PATH := "res://data/growth.json"
const LandGen := preload("res://scripts/land_gen.gd")
const TreeGen := preload("res://scripts/tree_gen.gd")
const VillageScript := preload("res://scripts/village.gd")

var main: Node
var cfg: Dictionary = {}
var level := 0                   ## steps done (0 = the map file as it is)
var steps: Array = []            ## [{bounds, water, rock, objects, caves}], in order (saved)
var base := Rect2i(0, 0, 48, 64) ## the land before any growth (the map file)
var _pending := false

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		_data = d if d is Dictionary else {"steps": 5, "per_side": [12, 10]}
	return _data


func setup(p_main: Node) -> void:
	main = p_main
	name = "MapGrowth"
	cfg = data()
	base = town().model.bounds


func town() -> RefCounted:
	return main.towns[0]


static func max_level() -> int:
	return int(data().get("steps", 5))


func per_side() -> Vector2i:
	var p: Array = cfg.get("per_side", [12, 10])
	return Vector2i(int(p[0]), int(p[1]))


## The land after `k` steps.
func bounds_for(k: int) -> Rect2i:
	return Rect2i(base.position - per_side() * k, base.size + per_side() * 2 * k)


## Enemy HP / damage multiplier of step `k`'s land (1.2, 1.4 ... 2.0).
func mult_for(k: int) -> float:
	return roundi((1.0 + float(cfg.get("enemy_step", 0.2)) * k) * 100.0) / 100.0


## The trigger: village mode, not at the last size, every cave cleared.
func ready_to_grow() -> bool:
	return VillageScript.on() and level < max_level() and town().all_caves_cleared()


## main._on_cave_cleared for the home city: grow at the end of this frame
## (caves.gd is still walking its cave list). `prefix`: "<cave> cleared!".
func on_cave_cleared(prefix := "") -> void:
	if ready_to_grow() and not _pending:
		_pending = true
		_grow_later.call_deferred(prefix)


func _grow_later(prefix: String) -> void:
	_pending = false
	if ready_to_grow():
		grow_next(true, prefix)


## Grow by one step now (tests call this directly, in any mode). False at the
## last size. `announce`: the status line ("The land grows! (2/5)") + chime.
func grow_next(announce := true, prefix := "") -> bool:
	if level >= max_level():
		return false
	var k := level + 1
	var step: Dictionary = LandGen.make(town(), k, bounds_for(k), cfg)
	apply(step, false)
	if announce and main.toolbar:
		var msg := "%s (%d/%d)" % [str(cfg.get("message", "The land grows!")), level, max_level()]
		main.show_message(msg if prefix == "" else "%s %s" % [prefix, msg], main.NEWS_SECONDS)
		main.sfx.play("research_done")
	return true


## Put step `step` on the map. `loading`: a save is being rebuilt (its camps
## and every cave's progress come back from the save afterwards).
func apply(step: Dictionary, loading: bool) -> void:
	var t: RefCounted = town()
	var k := steps.size() + 1
	var done: Dictionary = t.apply_land(step, loading)
	steps.append(step.duplicate(true))
	level = steps.size()
	if not loading:
		if t.camps != null:
			var counts: Array = cfg.get("camps", [1])
			var want := int(counts[clampi(k - 1, 0, counts.size() - 1)])
			# the hall keeps off the old land and its clear strip, like every other new thing
			var strip: Rect2i = done.old.grow(int(cfg.get("clear_strip", 3)))
			t.camps.place_land(k, t.model.bounds, strip, want, mult_for(k))
		if t.trees != null:
			t.trees.generate(TreeGen.band_tiles(t, k, t.trees.cfg))
		if main.village:
			main.village.emit_event("grow", {"town": 0, "level": level})
	grown.emit(level)


# --- Save games (version 8) --------------------------------------------------------

## {} until the map grew (a game that never grows writes no key).
func save_state() -> Dictionary:
	if level == 0:
		return {}
	return {"level": level, "steps": steps.duplicate(true)}


## Replay the saved steps (main.apply_save, before any building goes back).
func load_state(d) -> void:
	if not d is Dictionary:
		return
	for st in d.get("steps", []):
		apply(st, true)


## After a load: a save whose caves are all cleared grows now (version 7 and
## older: the trigger did not exist yet). `note`: a load note shown with it.
func after_load(note := "") -> void:
	if ready_to_grow():
		_grow_later.call_deferred(note)
	elif note != "":
		_say_later.call_deferred(note)


func _say_later(note: String) -> void:
	main.show_message(note, main.NEWS_SECONDS)


static func rect_of(a) -> Rect2i:
	return Rect2i(int(a[0]), int(a[1]), int(a[2]), int(a[3]))


static func _num(v) -> bool:
	return v is int or v is float


static func _nums(a, n: int) -> bool:
	return a is Array and a.size() == n and a.all(func(v): return _num(v))


## SaveGame.check_state: "" when a saved "growth" key is sound, else why not.
## Each step's bounds must hold the land before it; every rect has 4 numbers;
## every object a type and a tile; every cave an id, a tile and its waves.
static func check(d) -> bool:
	if not d is Dictionary:
		return false
	var lv = d.get("level", 0)
	var list = d.get("steps", [])
	if not _num(lv) or not list is Array or int(lv) < 0 or int(lv) > max_level() or list.size() != int(lv):
		return false
	var prev := Rect2i(0, 0, 48, 64)
	for st in list:
		if not st is Dictionary or not _nums(st.get("bounds"), 4):
			return false
		var r := rect_of(st.bounds)
		if not r.encloses(prev) or r == prev:
			return false
		for key in ["water", "rock"]:
			var rects = st.get(key, [])
			if not rects is Array or not rects.all(func(x): return _nums(x, 4)):
				return false
		var objs = st.get("objects", [])
		if not objs is Array or not objs.all(func(o): return o is Dictionary and o.get("type") is String and _nums(o.get("tile"), 2)):
			return false
		var cvs = st.get("caves", [])
		if not cvs is Array:
			return false
		for c in cvs:
			if not (c is Dictionary and c.get("id") is String and _nums(c.get("tile"), 2) and c.get("waves") is Array
					and not c.waves.is_empty() and c.waves.all(func(v): return _num(v)) and c.get("reward", {}) is Dictionary
					and _num(c.get("mult", 1.0)) and _num(c.get("leash_radius", 7)) and _num(c.get("spawn_radius", 3))):
				return false
		prev = r
	return true
