class_name SiteChunks
extends RefCounted
## A building site built in chunks (Jamie, 2026-12-14). The finished sprite is
## cut into BLOCK x BLOCK px blocks, keeping only blocks with something in them;
## the builder lays them bottom row first, each row in its own order, shuffled
## by the site's cell (two Houses differ, a reload looks the same). grid_view.gd
## draws floor(N x progress) of them (never past what was delivered) and drops
## each new one into place. Pure functions: no state, no node.

const BLOCK := 8                ## px (Jamie: 8 x 8, chunky enough to read as bricks)

static var _cache: Dictionary = {}   ## texture resource path -> Array of Rect2i


## The filled BLOCK x BLOCK blocks of `tex`, in texture pixels, row by row from
## the top. Cached per texture (the image is read once).
static func blocks_of(tex: Texture2D) -> Array:
	if tex == null:
		return []
	var key := tex.resource_path if tex.resource_path != "" else str(tex.get_instance_id())
	if _cache.has(key):
		return _cache[key]
	var img := tex.get_image()
	var out: Array = []
	if img != null:
		if img.is_compressed():
			img = img.duplicate()
			img.decompress()
		for by in ceili(float(img.get_height()) / BLOCK):
			for bx in ceili(float(img.get_width()) / BLOCK):
				var r := Rect2i(bx * BLOCK, by * BLOCK, BLOCK, BLOCK)
				if _filled(img, r):
					out.append(r)
	_cache[key] = out
	return out


static func _filled(img: Image, r: Rect2i) -> bool:
	for y in range(r.position.y, mini(r.end.y, img.get_height())):
		for x in range(r.position.x, mini(r.end.x, img.get_width())):
			if img.get_pixel(x, y).a > 0.0:
				return true
	return false


## `blocks` in laying order: the bottom row first, then up; inside a row a
## shuffle seeded by `cell` (the site's origin).
static func order(blocks: Array, cell: Vector2i) -> Array:
	var rows: Dictionary = {}
	for b in blocks:
		if not rows.has(b.position.y):
			rows[b.position.y] = []
		rows[b.position.y].append(b)
	var ys := rows.keys()
	ys.sort()
	ys.reverse()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cell)
	var out: Array = []
	for y in ys:
		var row: Array = rows[y]
		row.sort_custom(func(p, q): return p.position.x < q.position.x)
		for i in range(row.size() - 1, 0, -1):   # Fisher-Yates with the site's own generator
			var j := rng.randi_range(0, i)
			var t = row[i]
			row[i] = row[j]
			row[j] = t
		out.append_array(row)
	return out


## How many of `n` blocks stand at build `progress` with `delivered` of the cost
## brought (both 0..1): floor(n x the smaller).
static func laid(n: int, progress: float, delivered: float) -> int:
	return clampi(floori(float(n) * minf(progress, delivered) + 0.00001), 0, n)
