extends RefCounted
## Walls that anchor to rock and water (ALIVE stage 6). Pure rules on the grid:
## grid_view.gd asks them when a wall drag ends (carry the run on to the rock),
## when it draws a wall section (join the rock in the art) and while a wall tool
## is in hand (faint anchor marks).
##  - An anchor is a rock (obstacle, cliff) or water tile inside the map.
##  - A run's end with an anchor straight on from it, at most REACH free tiles
##    away, is carried on to it: those tiles get the same wall. The direction is
##    the run's own at that end; a single tile takes its nearest anchor.
##  - Diagonal contact also seals (army.gd: no corner cutting), but the run is
##    only ever carried on in a straight line, so the art always meets the rock.

const REACH := 2   ## free tiles a run may be carried on over (a gap of 1 or 2)
const SIDES := [[Vector2i.UP, 1], [Vector2i.RIGHT, 2], [Vector2i.DOWN, 4], [Vector2i.LEFT, 8]]
const DIRS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]


## Rock or water inside the map.
static func is_anchor(model: GridModel, c: Vector2i) -> bool:
	if not model.in_bounds(c):
		return false
	var t := model.terrain_at(c)
	return t == "rock" or t == "water"


## The sides of tile `c` (N=1 E=2 S=4 W=8) that touch rock or water.
static func sides(model: GridModel, c: Vector2i) -> int:
	var mask := 0
	for s in SIDES:
		if is_anchor(model, c + s[0]):
			mask |= int(s[1])
	return mask


## The gaps to fill so wall run `run` (tiles in the order they were laid)
## reaches rock or water: one Array of tiles a gap, at most one a run end.
## `free` = func(cell) -> bool (a wall may go there now). [] = nothing to do.
static func extension(model: GridModel, run: Array, free: Callable) -> Array:
	if run.is_empty():
		return []
	var ends := []   # [tile, [directions to look]]
	if run.size() == 1:
		ends.append([run[0], DIRS])
	else:
		ends.append([run[-1], [_dir(run[-2], run[-1])]])
		ends.append([run[0], [_dir(run[1], run[0])]])
	var out: Array = []
	for e in ends:
		var best = null
		for d in e[1]:
			var gap = gap_to_anchor(model, e[0], d, free)
			if gap == null:
				continue
			if best == null or gap.size() < best.size():
				best = gap
		if best != null and not best.is_empty() and not out.has(best):
			out.append(best)
	return out


## The free tiles from `end` (not included) straight on in direction `d` up to
## the first anchor, if it lies within REACH + 1 steps: [] = the end already
## touches it; null = no anchor in reach, or a tile on the way is not free.
static func gap_to_anchor(model: GridModel, end: Vector2i, d: Vector2i, free: Callable) -> Variant:
	var cells: Array = []
	for k in range(1, REACH + 2):
		var c := end + d * k
		if is_anchor(model, c):
			return cells
		if k > REACH or not model.in_bounds(c) or not free.call(c):
			return null
		cells.append(c)
	return null


## Free tiles in `rect` beside rock or water: [[tile, sides]], the faint marks a
## wall tool shows (a wall there joins that rock).
static func marks(model: GridModel, rect: Rect2i) -> Array:
	var out: Array = []
	var r := rect.intersection(model.bounds)
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := Vector2i(x, y)
			if model.terrain_at(c) != "" or model.building_at(c) != GridModel.NO_BUILDING:
				continue
			var s := sides(model, c)
			if s != 0:
				out.append([c, s])
	return out


## The run's direction from `a` to the next tile `b`, as one of the four
## straight steps (a diagonal step goes by its longer axis, x first).
static func _dir(a: Vector2i, b: Vector2i) -> Vector2i:
	var d := b - a
	if absi(d.x) >= absi(d.y):
		return Vector2i(signi(d.x), 0)
	return Vector2i(0, signi(d.y))
