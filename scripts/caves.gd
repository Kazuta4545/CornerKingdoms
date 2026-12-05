extends Node2D
## Enemy caves. The caves themselves come from the map being played
## (data/maps/<id>.json "caves"); data/caves.json holds the rules every cave
## shares (enemy type, wave delay, keep clearance). Each cave is a 2x2 block
## of "cave" terrain (nothing can be built on it, nobody walks through it).
##
## Waves: the first wave appears at the start. When every enemy of a wave is
## dead, the next wave appears after wave_delay seconds. Each wave puts its
## enemies on free tiles within spawn_radius of the cave, never two on
## touching tiles (spread out, not a blob). Positions come from a random
## generator seeded with the cave id and wave number, so every run is the same.
## After the last wave the cave is cleared: its sprite changes and its reward
## is paid once (each resource stops at the storage cap).
## Enemies stay within leash_radius of the cave (see army.gd).

signal cave_cleared(cave: Dictionary, paid: Dictionary)
signal wave_started(cave: Dictionary, wave: int)

const TILE := 16
const DEFAULT_PATH := "res://data/caves.json"
const BUILDING_DIR := "res://assets/sprites/buildings/"

var model: GridModel
var army: Node2D           ## army.gd
var economy: Economy       ## optional: rewards go into its stockpile
var caves: Array[Dictionary] = []
var raid_source: Dictionary = {}       ## separate from cave-clear progress
var enemy_kind := "burrowling"
var wave_delay := 3.0
var keep_clearance := 2.0
var _tex: Dictionary = {}


## `cave_list`: the map's caves (data/maps/<id>.json "caves"). The shared
## rules (enemy, wave_delay, keep_clearance) come from `path`.
func setup(p_model: GridModel, p_army: Node2D, p_economy: Economy, path := DEFAULT_PATH,
		cave_list: Array = [], start_camera_tile := Vector2i(-1, -1),
		start_keep_influence := 8.0) -> void:
	model = p_model
	army = p_army
	economy = p_economy
	show_behind_parent = true
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		push_error("caves: could not read %s" % path)
		return
	enemy_kind = str(data.get("enemy", enemy_kind))
	wave_delay = float(data.get("wave_delay", wave_delay))
	keep_clearance = float(data.get("keep_clearance", keep_clearance))
	var source_cfg: Dictionary = data.get("raid_source", {})
	for c in cave_list:
		caves.append(_make_cave(c, false))
	if not source_cfg.is_empty():
		var start_center := Vector2(-1, -1)
		if start_camera_tile.x >= 0 and start_camera_tile.y >= 0:
			start_center = Vector2(start_camera_tile) + Vector2(0.5, 0.5)
		var source_tile := _find_northern_source(start_center,
			float(source_cfg.get("keep_clearance", 5.0)), start_keep_influence)
		if source_tile != Vector2i(-1, -1):
			for dy in 2:
				for dx in 2:
					model.set_terrain(source_tile + Vector2i(dx, dy), "cave")
			raid_source = {"id": str(source_cfg.get("id", "north_burrow")),
				"name": str(source_cfg.get("name", "North Burrow")), "tile": source_tile,
				"center": Vector2(source_tile) + Vector2.ONE,
				"keep_clearance": float(source_cfg.get("keep_clearance", 5.0))}
	for f in ["cave", "cave_cleared"]:
		var p: String = BUILDING_DIR + f + ".png"
		_tex[f] = load(p) if ResourceLoader.exists(p) else null
	army.unit_died.connect(_on_unit_died)


## One cave from its map entry ({id, name, tile, waves, spawn_radius,
## leash_radius, reward, dungeon, dungeon_name}; a grown map's caves also have
## "mult": their enemies' HP / damage multiplier). Puts its 2x2 cave terrain
## down (`quiet`: no terrain_changed, see map growth).
func _make_cave(c: Dictionary, quiet: bool) -> Dictionary:
	var tile := Vector2i(int(c.tile[0]), int(c.tile[1]))
	var cave := {
		"id": str(c.id), "name": str(c.get("name", c.id)), "tile": tile,
		"center": Vector2(tile) + Vector2(1, 1),   # middle of the 2x2 block, in tiles
		"waves": c.get("waves", [3]).map(func(n): return int(n)),
		"spawn_radius": float(c.get("spawn_radius", 3)),
		"leash_radius": float(c.get("leash_radius", 7)),
		"reward": c.get("reward", {}),
		"dungeon": str(c.get("dungeon", c.id)), "dungeon_name": str(c.get("dungeon_name", "")),
		"wave": 0, "alive": [], "delay": 0.0, "cleared": false, "paid": {},
	}
	if c.has("mult"):
		cave["mult"] = float(c.mult)
	for dy in 2:
		for dx in 2:
			model.set_terrain(tile + Vector2i(dx, dy), "cave", quiet)
	return cave


## Map growth: the caves of a new step of land (same entries as a map file,
## plus "mult"). Their terrain goes down quietly; call register_new_leashes()
## once the army's grids know the new land. Their first wave comes on the next
## tick, as on a fresh map (a save being loaded sets their progress after).
func add_caves(cave_list: Array) -> Array[Dictionary]:
	var added: Array[Dictionary] = []
	for c in cave_list:
		var cave := _make_cave(c, true)
		caves.append(cave)
		added.append(cave)
	queue_redraw()
	return added


## Call after the army's nav grid knows the cave tiles (army.rebuild_nav()).
func register_leashes() -> void:
	for c in caves:
		army.register_leash(c.id, c.center, c.leash_radius)


## Leashes of caves added by a growth step (add_caves()).
func register_new_leashes(added: Array) -> void:
	for c in added:
		army.register_leash(c.id, c.center, c.leash_radius)


## Find open 2x2 terrain close to the north edge, near the map centre.
## Scanning out from the centre avoids colliding with the map's corner caves.
func _find_northern_source(start_keep_center := Vector2(-1, -1), source_clearance := 5.0,
		keep_influence := 8.0) -> Vector2i:
	var preferred_x := model.width / 2 - 1
	for y in range(1, mini(10, model.height - 1)):
		for offset in range(model.width):
			for x in [preferred_x - offset, preferred_x + offset]:
				var tile := Vector2i(x, y)
				if x < 0 or x + 1 >= model.width:
					continue
				var open := true
				for dy in 2:
					for dx in 2:
						if model.terrain_at(tile + Vector2i(dx, dy)) != "":
							open = false
				if open and start_keep_center.x >= 0:
					var source_center := Vector2(tile) + Vector2.ONE
					if source_center.distance_to(start_keep_center) < keep_influence + source_clearance + keep_clearance:
						open = false
				if open:
					return tile
	return Vector2i(-1, -1)


## [{center, leash}] for Territory (the Keep must stay away from caves).
func keep_rules() -> Array:
	var out: Array = caves.map(func(c): return {"center": c.center, "leash": c.leash_radius})
	if not raid_source.is_empty():
		out.append({"center": raid_source.center, "leash": raid_source.keep_clearance})
	return out


func get_cave(id: String) -> Dictionary:
	for c in caves:
		if c.id == id:
			return c
	return {}


func _process(delta: float) -> void:
	tick(delta)


## Advance waves by `delta` seconds (tests call this directly).
func tick(delta: float) -> void:
	for c in caves:
		if c.cleared or not c.alive.is_empty():
			continue
		if c.wave >= c.waves.size():
			_clear(c)
			continue
		c.delay -= delta
		if c.delay <= 0.0:
			spawn_wave(c)


func spawn_wave(c: Dictionary) -> void:
	var n: int = c.waves[c.wave]
	var extra := {"cave": c.id}
	if c.has("mult"):
		extra["mult"] = c.mult   # a grown map's newer land: stronger enemies
	for t in spawn_tiles(c, n, c.wave):
		extra["home"] = t
		var u: Dictionary = army.spawn(enemy_kind, t, extra.duplicate())
		c.alive.append(u.uid)
	c.wave += 1
	c.delay = wave_delay
	wave_started.emit(c, c.wave)
	queue_redraw()


## `n` free tiles within spawn_radius of the cave, no two touching (8-way).
func spawn_tiles(c: Dictionary, n: int, wave: int) -> Array[Vector2i]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:%d" % [c.id, wave])
	var g: AStarGrid2D = army.leash[c.id].astar if army.leash.has(c.id) else army.astar
	var r: float = c.spawn_radius
	var candidates: Array[Vector2i] = []
	for y in range(floori(c.center.y - r) - 1, ceili(c.center.y + r) + 1):
		for x in range(floori(c.center.x - r) - 1, ceili(c.center.x + r) + 1):
			var t := Vector2i(x, y)
			if army.grid_ok(g, t) and army.claimed_by(t) == 0 \
					and (Vector2(t) + Vector2(0.5, 0.5)).distance_to(c.center) <= r + 0.5:
				candidates.append(t)
	# Seeded shuffle (Fisher-Yates) so the layout is the same every run.
	for i in range(candidates.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = tmp
	var out: Array[Vector2i] = []
	for spacing in [2, 1]:   # spread out; only crowd if there's really no room
		for t in candidates:
			if out.size() >= n:
				break
			if out.has(t):
				continue
			var ok := true
			for o in out:
				if maxi(absi(o.x - t.x), absi(o.y - t.y)) < spacing:
					ok = false
					break
			if ok:
				out.append(t)
	return out


func _on_unit_died(u: Dictionary) -> void:
	if u.cave == "":
		return
	var c := get_cave(u.cave)
	if not c.is_empty():
		c.alive.erase(u.uid)


func _clear(c: Dictionary) -> void:
	c.cleared = true
	var paid := {}
	for r in c.reward:
		var got := 0.0
		if economy:
			got = economy.resources.add(str(r), float(c.reward[r]))
		paid[str(r)] = floori(got)
	c.paid = paid
	cave_cleared.emit(c, paid)
	queue_redraw()


## Wave progress of every cave (save games).
func save_state() -> Array:
	var out := []
	for c in caves:
		out.append({"id": c.id, "wave": c.wave, "alive": c.alive.duplicate(), "delay": c.delay,
			"cleared": c.cleared, "paid": c.paid.duplicate()})
	return out


## Put the wave progress back (units are loaded by the army). No reward is
## paid again for a cave that was already cleared.
func load_state(list: Array) -> void:
	for s in list:
		var c := get_cave(str(s.get("id", "")))
		if c.is_empty():
			continue
		c.wave = int(s.get("wave", 0))
		c.alive = Array(s.get("alive", [])).duplicate()
		c.delay = float(s.get("delay", 0.0))
		c.cleared = bool(s.get("cleared", false))
		c.paid = Dictionary(s.get("paid", {})).duplicate()
	queue_redraw()


func cleared_count() -> int:
	return caves.filter(func(c): return c.cleared).size()


func _draw() -> void:
	for c in caves:
		var tex: Texture2D = _tex.get("cave_cleared" if c.cleared else "cave")
		var at := Vector2(c.tile * TILE)
		if tex:
			draw_texture(tex, at)
		else:
			draw_rect(Rect2(at, Vector2(32, 32)), Color("595b68") if not c.cleared else Color("aeaeb0"))
	if not raid_source.is_empty():
		var at := Vector2(raid_source.tile * TILE)
		var tex: Texture2D = _tex.get("cave")
		if tex:
			draw_texture(tex, at, Color("d98a68"))
		else:
			draw_rect(Rect2(at, Vector2(32, 32)), Color("9f4b3f"))
