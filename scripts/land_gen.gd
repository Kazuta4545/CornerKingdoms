extends RefCounted
## The land of one map growth step (map_growth.gd): caves, lakes, rock blobs
## and map objects for the band between the old land and the new bounds.
## Numbers in data/growth.json.
##
## Rules (checked against the live game when the step happens):
## - nothing goes within `clear_strip` tiles of the old land, so the old border
##   stays walkable and no building there can be walled in;
## - caves sit `cave_edge` tiles inside the new outer edge like the hand-made
##   maps (corners first, then the middle of each side, then the quarters);
##   a cave's leash holds no building, its leash stays apart from every other
##   cave's leash, it keeps the Keep rule (keep influence + leash + clearance)
##   and its spawn ring stays outside the player's land when there is room;
## - lakes, rocks and objects keep away from the new caves' spawn rings;
## - every new cave mouth can be reached on foot from the Keep (map objects
##   count as breakable); if not, the terrain is rolled again (caves stay).
## Seeds: the map id + the step (+ the retry for the terrain), so the same
## game gives the same land. The result is a plain Dictionary that
## map_growth.gd saves as it is (save version 8), so a later change here never
## changes a saved game.

## {bounds: [x, y, w, h], water: [[x, y, w, h]...], rock: [...],
## objects: [{type, tile: [x, y]}], caves: [map cave entries + "mult"]}
static func make(town, k: int, new_land: Rect2i, cfg: Dictionary) -> Dictionary:
	var old: Rect2i = town.model.bounds
	var caves := _place_caves(town, k, old, new_land, cfg)
	var step := {}
	for attempt in 12:
		step = _with_terrain(town, k, old, new_land, cfg, caves, attempt)
		if reachable(town, step, new_land):
			return step
	step.water = []   # last resort: no terrain can wall anything in
	step.rock = []
	step.objects = []
	return step


static func _rect_arr(r: Rect2i) -> Array:
	return [r.position.x, r.position.y, r.size.x, r.size.y]


static func _div(a: int, b: int) -> int:
	return floori(float(a) / b)


## Distance (tiles) from point `p` to the nearest tile centre of rectangle `r`.
static func _dist_to_rect(p: Vector2, r: Rect2i) -> float:
	var dx := maxf(maxf(r.position.x + 0.5 - p.x, 0.0), p.x - (r.end.x - 0.5))
	var dy := maxf(maxf(r.position.y + 0.5 - p.y, 0.0), p.y - (r.end.y - 0.5))
	return Vector2(dx, dy).length()


# --- Caves -----------------------------------------------------------------------

static func _place_caves(town, k: int, old: Rect2i, land: Rect2i, cfg: Dictionary) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:land:%d:caves" % [town.map_id, k])
	var counts: Array = cfg.get("caves", [3])
	var want := int(counts[clampi(k - 1, 0, counts.size() - 1)])
	var e := int(cfg.get("cave_edge", 3))
	var L := land.position.x
	var T := land.position.y
	var R := land.end.x
	var B := land.end.y
	var cx := _div(L + R, 2) - 1
	var cy := _div(T + B, 2) - 1
	var groups := [
		[Vector2i(L + e, T + e), Vector2i(R - 2 - e, T + e), Vector2i(L + e, B - 2 - e), Vector2i(R - 2 - e, B - 2 - e)],
		[Vector2i(cx, T + e), Vector2i(cx, B - 2 - e), Vector2i(L + e, cy), Vector2i(R - 2 - e, cy)],
		[Vector2i(L + _div(R - L, 4) - 1, T + e), Vector2i(L + _div(3 * (R - L), 4) - 1, T + e),
			Vector2i(L + _div(R - L, 4) - 1, B - 2 - e), Vector2i(L + _div(3 * (R - L), 4) - 1, B - 2 - e),
			Vector2i(L + e, T + _div(B - T, 4) - 1), Vector2i(L + e, T + _div(3 * (B - T), 4) - 1),
			Vector2i(R - 2 - e, T + _div(B - T, 4) - 1), Vector2i(R - 2 - e, T + _div(3 * (B - T), 4) - 1)],
	]
	var order: Array = []
	for g in groups:
		var list: Array = g.duplicate()
		for i in range(list.size() - 1, 0, -1):   # seeded shuffle within the group
			var j := rng.randi_range(0, i)
			var tmp = list[i]
			list[i] = list[j]
			list[j] = tmp
		for t in list:
			# a little wobble so the land does not look stamped
			order.append(Vector2i(t) + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2)))
	var accepted: Array = []
	for strict in [true, false]:
		for t in order:
			if accepted.size() >= want:
				break
			if _cave_ok(town, t, accepted, old, land, cfg, strict):
				accepted.append(_cave_entry(town, k, accepted, t, cfg, rng))
	if accepted.is_empty():
		# Never stop the chain: the free 2x2 farthest from every building.
		var best := Vector2i.ZERO
		var best_d := -1.0
		for y in range(T + 2, B - 3, 2):
			for x in range(L + 2, R - 3, 2):
				var t := Vector2i(x, y)
				if not _cave_free(town, t, old, land, cfg):
					continue
				var d := INF
				for info in town.model.buildings_view().values():
					d = minf(d, _dist_to_rect(Vector2(t) + Vector2.ONE, Rect2i(info.origin, info.size)))
				if d > best_d:
					best_d = d
					best = t
		if best_d >= 0.0:
			accepted.append(_cave_entry(town, k, accepted, best, cfg, rng))
	return accepted


## The 2x2 block at `t` lies on the new land, off the clear strip, on empty tiles.
static func _cave_free(town, t: Vector2i, old: Rect2i, land: Rect2i, cfg: Dictionary) -> bool:
	var rect := Rect2i(t, Vector2i(2, 2))
	if not land.encloses(rect) or rect.intersects(old.grow(int(cfg.get("clear_strip", 3)))):
		return false
	for dy in 2:
		for dx in 2:
			var c := t + Vector2i(dx, dy)
			if town.model.terrain_at(c) != "" or town.model.building_at(c) != GridModel.NO_BUILDING:
				return false
	return true


static func _cave_ok(town, t: Vector2i, accepted: Array, old: Rect2i, land: Rect2i, cfg: Dictionary, strict: bool) -> bool:
	if not _cave_free(town, t, old, land, cfg):
		return false
	var cave_cfg: Dictionary = cfg.get("cave", {})
	var leash := float(cave_cfg.get("leash_radius", 7))
	var spawn := float(cave_cfg.get("spawn_radius", 3))
	var center := Vector2(t) + Vector2.ONE
	var model: GridModel = town.model
	for info in model.buildings_view().values():
		if _dist_to_rect(center, Rect2i(info.origin, info.size)) <= leash:
			return false
	for c in town.caves.caves:
		if center.distance_to(c.center) < leash + float(c.leash_radius):
			return false
	for c in accepted:
		if center.distance_to(Vector2(c.tile[0], c.tile[1]) + Vector2.ONE) < leash * 2.0:
			return false
	if not town.caves.raid_source.is_empty() and center.distance_to(town.caves.raid_source.center) < leash + 5.0:
		return false
	var keep_id: int = town.territory.keep_id()
	if keep_id != GridModel.NO_BUILDING:
		var info: Dictionary = model.buildings_view()[keep_id]
		var kc := Vector2(info.origin) + Vector2(info.size) / 2.0
		var need := float(town.territory.keep_type().get("influence", 8)) + leash + float(town.territory.keep_clearance)
		if center.distance_to(kc) < need:
			return false
	if town.camps != null:
		for camp in town.camps.camps:
			if not camp.won and not camp.get("lost", false) \
					and center.distance_to(camp.center) < town.camps.ring() + leash + 3.0:
				return false
	if strict:   # the spawn ring stays outside the player's land
		for y in range(floori(center.y - spawn) - 1, ceili(center.y + spawn) + 1):
			for x in range(floori(center.x - spawn) - 1, ceili(center.x + spawn) + 1):
				var c := Vector2i(x, y)
				if (Vector2(c) + Vector2(0.5, 0.5)).distance_to(center) <= spawn + 0.5 and town.territory.is_inside(c):
					return false
	return true


static func _cave_entry(town, k: int, accepted: Array, t: Vector2i, cfg: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var cave_cfg: Dictionary = cfg.get("cave", {})
	var i := accepted.size()
	var pats: Array = cave_cfg.get("waves", [[3, 4]])
	var add := floori(float(k) / maxf(float(cfg.get("wave_every", 2)), 1.0))
	var waves: Array = Array(pats[i % pats.size()]).map(func(n): return int(n) + add)
	var rewards: Array = cave_cfg.get("rewards", [{"stone": 30, "gold": 20}])
	var base_rw: Dictionary = rewards[i % rewards.size()]
	var rk := 1.0 + float(cfg.get("reward_step", 0.25)) * k
	var reward := {}
	for r in base_rw:
		reward[str(r)] = roundi(float(base_rw[r]) * rk)
	var dungeons: Array = cave_cfg.get("dungeons", ["hollow", "den", "pit"])
	return {
		"id": "g%d_%d" % [k, i], "name": _name(town, accepted, cfg, rng), "tile": [t.x, t.y],
		"waves": waves, "spawn_radius": int(cave_cfg.get("spawn_radius", 3)),
		"leash_radius": int(cave_cfg.get("leash_radius", 7)), "reward": reward,
		"dungeon": str(dungeons[(i + k) % dungeons.size()]), "dungeon_name": "",
		"mult": roundi((1.0 + float(cfg.get("enemy_step", 0.2)) * k) * 100.0) / 100.0,   # 1.2, 1.4 ... (exact in a save file)
	}


## "Far Hollow": a name no cave of this map has yet.
static func _name(town, accepted: Array, cfg: Dictionary, rng: RandomNumberGenerator) -> String:
	var names: Dictionary = cfg.get("names", {})
	var first: Array = names.get("first", ["Far"])
	var last: Array = names.get("last", ["Hollow"])
	var used := {}
	for c in town.caves.caves:
		used[str(c.name)] = true
	for c in accepted:
		used[str(c.name)] = true
	var nm := ""
	for _try in 40:
		nm = "%s %s" % [first[rng.randi_range(0, first.size() - 1)], last[rng.randi_range(0, last.size() - 1)]]
		if not used.has(nm):
			return nm
	return "%s %d" % [nm, accepted.size() + 1]


# --- Terrain ---------------------------------------------------------------------

static func _with_terrain(town, k: int, old: Rect2i, land: Rect2i, cfg: Dictionary, caves: Array,
		attempt: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:land:%d:%d" % [town.map_id, k, attempt])
	var step := {"bounds": _rect_arr(land), "water": [], "rock": [], "objects": [], "caves": caves.duplicate(true)}
	var planned := {}   # Vector2i -> true: new terrain of this step
	for c in caves:
		for dy in 2:
			for dx in 2:
				planned[Vector2i(c.tile[0], c.tile[1]) + Vector2i(dx, dy)] = true
	var keep_off := old.grow(int(cfg.get("clear_strip", 3)))
	var spawn := float(cfg.get("cave", {}).get("spawn_radius", 3))
	var cave_centers: Array = caves.map(func(c): return Vector2(c.tile[0], c.tile[1]) + Vector2.ONE)
	var free := func(c: Vector2i) -> bool:
		if not land.has_point(c) or keep_off.has_point(c) or planned.has(c):
			return false
		if town.model.terrain_at(c) != "" or town.model.building_at(c) != GridModel.NO_BUILDING:
			return false
		for cc in cave_centers:
			if (Vector2(c) + Vector2(0.5, 0.5)).distance_to(cc) <= spawn + 2.0:
				return false
		return true
	# Lakes: a core with up to two bumps; rock blobs: plain blocks. One tile of
	# open ground stays around each, so they never merge into a wall.
	for kind in [["water", "lakes", Vector2i(3, 2), Vector2i(6, 4)], ["rock", "rocks", Vector2i(2, 2), Vector2i(5, 3)]]:
		var rr: Array = cfg.get(kind[1], [1, 3])
		var n := rng.randi_range(int(rr[0]), int(rr[1]))
		for _i in n:
			for _try in 40:
				var w := rng.randi_range(kind[2].x, kind[3].x)
				var h := rng.randi_range(kind[2].y, kind[3].y)
				var at := Vector2i(rng.randi_range(land.position.x, land.end.x - w), rng.randi_range(land.position.y, land.end.y - h))
				var rects: Array = [Rect2i(at, Vector2i(w, h))]
				if kind[0] == "water" and h >= 3:
					if rng.randf() < 0.6:
						rects.append(Rect2i(at + Vector2i(-1, 1), Vector2i(1, h - 2)))
					if rng.randf() < 0.6:
						rects.append(Rect2i(at + Vector2i(w, 1), Vector2i(1, h - 2)))
				var ok := true
				for r in rects:
					for y in range(r.position.y - 1, r.end.y + 1):
						for x in range(r.position.x - 1, r.end.x + 1):
							var c := Vector2i(x, y)
							var inside: bool = r.has_point(c)
							if inside and not free.call(c):
								ok = false
							elif not inside and planned.has(c):
								ok = false   # keep a gap to the other new terrain
				if not ok:
					continue
				for r in rects:
					step[kind[0]].append(_rect_arr(r))
					for y in range(r.position.y, r.end.y):
						for x in range(r.position.x, r.end.x):
							planned[Vector2i(x, y)] = true
				break
	var types: Array = cfg.get("object_types", ["rock", "crate", "barrel"])
	var orange: Array = cfg.get("objects", [2, 4])
	var n_obj := rng.randi_range(int(orange[0]), int(orange[1]))
	for _i in n_obj:
		for _try in 40:
			var c := Vector2i(rng.randi_range(land.position.x, land.end.x - 1), rng.randi_range(land.position.y, land.end.y - 1))
			if free.call(c):
				step.objects.append({"type": str(types[rng.randi_range(0, types.size() - 1)]), "tile": [c.x, c.y]})
				planned[c] = true
				break
	return step


## True when every cave of `step` can be reached on foot from the Keep (or the
## map's start tile before there is a Keep): lakes, rocks, caves and camp halls
## block, map objects count as breakable, buildings are the player's business.
static func reachable(town, step: Dictionary, land: Rect2i) -> bool:
	var model: GridModel = town.model
	var blocked := {}
	for key in ["water", "rock"]:
		for r in step.get(key, []):
			for y in range(int(r[1]), int(r[1]) + int(r[3])):
				for x in range(int(r[0]), int(r[0]) + int(r[2])):
					blocked[Vector2i(x, y)] = true
	var targets: Array = []
	for c in step.get("caves", []):
		var t := Vector2i(int(c.tile[0]), int(c.tile[1]))
		for dy in 2:
			for dx in 2:
				blocked[t + Vector2i(dx, dy)] = true
		targets.append(t)
	var start := Vector2i(model.width / 2, model.height / 2) + model.origin
	var keep_id: int = town.territory.keep_id()
	if keep_id != GridModel.NO_BUILDING:
		var info: Dictionary = model.buildings_view()[keep_id]
		start = info.origin + info.size / 2
	else:
		var st: Array = town.map_data.get("start_camera_tile", [])
		if st.size() == 2:
			start = Vector2i(int(st[0]), int(st[1]))
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for d in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var n: Vector2i = c + d
			if seen.has(n) or not land.has_point(n) or blocked.has(n):
				continue
			var kind := model.terrain_at(n)
			if kind != "" and kind != "object":
				continue
			seen[n] = true
			queue.append(n)
	for t in targets:
		var ok := false
		for y in range(t.y - 1, t.y + 3):
			for x in range(t.x - 1, t.x + 3):
				if seen.has(Vector2i(x, y)):
					ok = true
		if not ok:
			return false
	return true
