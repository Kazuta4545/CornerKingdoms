class_name Impress
extends RefCounted
## Impressiveness (village mode, one number per city), Black & White 2 style:
## how impressive the village looks to the people in it.
##   value = standing + bonus
## standing: what stands. Every building type has its own "impress" value in
## buildings.json (Keep 3, Market 1.5, Monument 25, Road 0.05 ...); the n-th
## building of one type counts x `repeat`^(n-1), so ten Houses are not ten
## times one House; each distinct type of at least `variety_min` adds `variety`.
## bonus: what happened. event() adds points (tech researched, cave cleared,
## camp won, raider killed, a wonder built, a want fulfilled), scaled by how
## many villagers witnessed it (an empty town impresses nobody); happy
## villagers add a trickle; after `grace` seconds without an event the bonus
## decays slowly.
## levels (data/impress.json) give real effects: how many villagers the city
## can hold, how fast newcomers arrive, extra influence radius, and the
## Monument ("needs_impress": 2). Below `welcome` nobody moves in.
## Nothing here holds the town (no reference cycle): tick() gets it.

signal level_changed(level: int, up: bool)
signal gained(points: float, why: String)

const DEFAULT_PATH := "res://data/impress.json"

var model: GridModel
var catalog: BuildingCatalog
var cfg: Dictionary = {}
var levels: Array = []
var bonus := 0.0
var grace := 0.0                  ## seconds left before the bonus starts to decay
var level := 0
var _standing := 0.0
var _dirty := true
## Optional Cell -> bool: true on settlement (camp) land. A camp's own buildings
## stand there and must not count as the player's impressiveness.
var foreign: Callable = Callable()


func _init(p_model: GridModel, p_catalog: BuildingCatalog, path := DEFAULT_PATH) -> void:
	model = p_model
	catalog = p_catalog
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if d is Dictionary:
		cfg = d
		levels = d.get("levels", [])
	else:
		push_error("impress: could not read %s" % path)
	model.building_placed.connect(_on_changed)
	model.building_removed.connect(_on_removed)


func _on_changed(_id: int) -> void:
	_dirty = true


func _on_removed(_id: int, _info: Dictionary) -> void:
	_dirty = true


# --- The number -----------------------------------------------------------------

## What stands: per-type values with diminishing repeats, plus variety.
func standing() -> float:
	if _dirty:
		_dirty = false
		var counts := {}
		for info in model.buildings_view().values():
			if foreign.is_valid():
				var f: Vector2 = Vector2(info.origin) + Vector2(info.size) / 2.0
				if foreign.call(Vector2i(floori(f.x), floori(f.y))):
					continue
			counts[info.type] = int(counts.get(info.type, 0)) + 1
		var repeat := float(cfg.get("repeat", 0.8))
		var total := 0.0
		for t in counts:
			var v := float(catalog.get_type(t).get("impress", 0.0))
			if v <= 0.0:
				continue
			var n := int(counts[t])
			total += v * (1.0 - pow(repeat, n)) / maxf(1.0 - repeat, 0.0001) if repeat < 1.0 else v * n
			if v >= float(cfg.get("variety_min", 0.4)):
				total += float(cfg.get("variety", 1.0))
		_standing = total
	return _standing


func value() -> float:
	return standing() + bonus


## Level index for the current value.
func level_for(v: float) -> int:
	var out := 0
	for i in levels.size():
		if v >= float(levels[i].at):
			out = i
	return out


func level_name(i := -1) -> String:
	var l: int = level if i < 0 else i
	return str(levels[l].name) if l < levels.size() else ""


## Points still missing for the next level (0 at the top).
func next_at() -> float:
	return float(levels[level + 1].at) if level + 1 < levels.size() else 0.0


## "Admired 74 -> Legendary 130"
func text() -> String:
	var s := "%s %d" % [level_name(), floori(value())]
	if next_at() > 0.0:
		s += " -> %s %d" % [level_name(level + 1), int(next_at())]
	return s


## "" if building `type` may be built at this level, else why not.
func building_lock(type: Dictionary) -> String:
	var need := int(type.get("needs_impress", 0))
	if need <= level:
		return ""
	return "Needs %s" % level_name(need)


# --- Effects (what the level does) -------------------------------------------------

func level_data() -> Dictionary:
	return levels[level] if level < levels.size() else {}


func welcome() -> bool:
	return value() >= float(cfg.get("welcome", 0.0))


# --- Events and time ------------------------------------------------------------------

## Fraction of an event's points that counts with `witnesses` villagers around.
func witness_factor(witnesses: int) -> float:
	var w: Dictionary = cfg.get("witness", {})
	var full := maxf(float(w.get("full_at", 4)), 1.0)
	return clampf(float(witnesses) / full, float(w.get("min", 0.25)), 1.0) if witnesses > 0 else 0.0


## An impressive thing happened (name from data "events"). `witnesses` = the
## villagers of this city. Returns the points added.
func event(name: String, witnesses: int, scale := 1.0) -> float:
	var pts := float(cfg.get("events", {}).get(name, 0.0)) * scale * witness_factor(witnesses)
	if pts <= 0.0:
		return 0.0
	bonus = minf(bonus + pts, float(cfg.get("bonus_cap", 150)))
	grace = float(cfg.get("decay", {}).get("grace", 45.0))
	gained.emit(pts, name)
	_update_level()
	return pts


## Seconds of play. `pool` = villagers, `mood` = their mean mood 0..100.
func tick(delta: float, pool: int, mood: float) -> void:
	if grace > 0.0:
		var used := minf(grace, delta)
		grace -= used
		delta -= used
	if grace <= 0.0 and bonus > 0.0 and delta > 0.0:
		bonus = maxf(bonus - float(cfg.get("decay", {}).get("per_second", 0.05)) * delta, 0.0)
	var h: Dictionary = cfg.get("happy", {})
	if pool > 0 and mood >= float(h.get("mood", 70)):
		bonus = minf(bonus + float(h.get("per_villager_second", 0.02)) * pool * delta, float(cfg.get("bonus_cap", 150)))
	_update_level()


func _update_level() -> void:
	var l := level_for(value())
	if l != level:
		var up := l > level
		level = l
		level_changed.emit(level, up)


## Hand the effects of the current level to the villager pool and the land.
func apply(jobs: Jobs, territory: Territory) -> void:
	var d := level_data()
	if jobs:
		jobs.welcome = welcome()
		var cap := int(d.get("villager_cap", 0))
		jobs.cap = cap if cap > 0 else 1000000
		jobs.speed = float(d.get("speed", 1.0))
	if territory:
		territory.set_impress_bonus(float(d.get("radius", 0)))


# --- Save games ---------------------------------------------------------------------------

func save_state() -> Dictionary:
	return {"bonus": bonus, "grace": grace, "level": level}


func load_state(s: Dictionary) -> void:
	bonus = clampf(float(s.get("bonus", 0.0)), 0.0, float(cfg.get("bonus_cap", 150)))
	grace = maxf(float(s.get("grace", 0.0)), 0.0)
	_dirty = true
	level = level_for(value())   # no "level up" pop-ups for a loaded game
