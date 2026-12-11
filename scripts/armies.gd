extends RefCounted
class_name Armies
## Armies as flags (Black & White 2 style): a player never selects a soldier,
## only a flag. A flag is one kind of soldier (Shieldmen or Archers, never
## mixed), holds up to every free soldier of that kind, and lives in the world
## (and, from step 5, as a corner button). At most MAX_ARMIES per town.
##
## The soldiers stay individuals in army.gd: a unit's "army" field is the id of
## its flag (0 = free, defending the town on its own as idle soldiers always
## have). Everything else - health, XP, ranks, deaths - is untouched; a flag's
## size is just how many living units carry its id, and a flag with none goes.
##
## Selection marks the members' "selected" flag exactly as the old soldier
## selection did, so the status line, HP numbers and orders in army.gd work
## unchanged.

signal changed            ## flags made, resized, removed, or a size changed

## Eight armies of ten: a town can guard several sides at once, and the most
## soldiers all the armies hold together stays 80 (8 x 10 = the old 4 x 20).
const MAX_ARMIES := 8
## Flag cloth colours, one per army, in the order they were made. A new flag
## takes the first colour no living flag is using, so no two armies ever share
## one. 1-4 are the original four (red, blue, green, gold); 5-8 were added for
## the eight armies and stay clear of the raiders' and camp soldiers' purple,
## the HP bars' orange and the terrain greens/browns. They are drawn in code
## (world flag, corner icon, phone deck button), so they need not be palette
## colours.
const COLOURS := ["c2493a", "3f6fd8", "4f9c46", "c9a227", "28b7c4", "d9558f", "b07fe0", "9ccc3c"]
## One flag (one army) holds at most this many soldiers, whatever the drag says.
const MAX_ARMY := 10
const PLURAL := {"melee": "Shieldmen", "ranged": "Archers"}

var army: Node2D                  ## army.gd: where the soldiers are
var model: GridModel
## Every army node whose soldiers a flag can hold: the town's first, then one
## per dungeon world (dungeons.gd registers them). Units keep their "army" id
## when they walk into a dungeon, so a flag's soldiers can be down there.
var sources: Array = []
## [{id: int, kind: String, tile: Vector2i, colour: String}] in the order made.
var flags: Array = []
var next_id := 1
## The flag whose army is selected (0 = nothing selected).
var selected_id := 0
## The free-soldier guard post: how far from its Barracks a free soldier waits.
var max_armies := MAX_ARMIES


func setup(p_army: Node2D, p_model: GridModel) -> void:
	army = p_army
	model = p_model
	sources = [army]
	army.unit_died.connect(_on_unit_died)
	army.soldiers_changed.connect(_on_soldiers_changed)


## Another army node that can hold this town's soldiers (a dungeon world).
func register_source(node: Node2D) -> void:
	if not sources.has(node):
		sources.append(node)


## A dungeon world: its soldiers count towards the flags, and their deaths
## drop a flag exactly like the town's do.
func watch(node: Node2D) -> void:
	register_source(node)
	node.unit_died.connect(_on_unit_died)
	node.soldiers_changed.connect(_on_soldiers_changed)


## The living soldiers of flag `id` inside army node `node` ({} = every source).
func units_in(node: Node2D, id: int) -> Array:
	if id == 0 or node == null:
		return []
	return node.soldiers().filter(func(u): return int(u.get("army", 0)) == id)


# --- Reading ----------------------------------------------------------------------

func label(kind: String) -> String:
	if PLURAL.has(kind):
		return PLURAL[kind]
	var d: Dictionary = army.party_def(kind)
	return str(d.get("name", kind)) + "s"


func flag_of(id: int) -> Dictionary:
	for f in flags:
		if int(f.id) == id:
			return f
	return {}


## The living soldiers of flag `id`, wherever they are (town or a dungeon).
func soldiers_of(id: int) -> Array:
	if id == 0:
		return []
	var out := []
	for s in sources:
		if is_instance_valid(s):
			out += units_in(s, id)
	return out


func count_of(id: int) -> int:
	return soldiers_of(id).size()


## Soldiers of `kind` that no flag holds (they defend the town on their own).
func free_units(kind := "") -> Array:
	return army.soldiers().filter(func(u): return int(u.get("army", 0)) == 0 and (kind == "" or u.kind == kind))


func free_count(kind := "") -> int:
	return free_units(kind).size()


## The biggest size flag `id` could be right now: its own soldiers plus every
## free soldier of its kind.
func max_size_of(id: int) -> int:
	var f := flag_of(id)
	if f.is_empty():
		return 0
	return mini(MAX_ARMY, count_of(id) + pending_of(id) + free_count(str(f.kind)))


## The colour of flag `id` (a name in the flag art and the corner icon).
func colour_of(id: int) -> String:
	var f := flag_of(id)
	return str(f.get("colour", COLOURS[0]))


## The first colour no living flag is using. A new flag takes it, so no two
## armies ever share a colour; with all eight taken it reuses one in order
## (only reachable once a save carries more flags than colours).
func free_colour() -> String:
	for c in COLOURS:
		var taken := false
		for f in flags:
			if str(f.get("colour", "")) == c:
				taken = true
				break
		if not taken:
			return c
	return COLOURS[flags.size() % COLOURS.size()]



## "", if a flag of `kind` can be made now, else why not.
func can_create(kind: String) -> String:
	if flags.size() >= max_armies:
		return "At most %d armies" % max_armies
	if free_count(kind) <= 0:
		return "No free %s: train some at %s" % [label(kind).to_lower(), trained_at(kind)]
	return ""


## The building that trains `kind` (a flag can only be pulled out of it).
static func trained_at(kind: String) -> String:
	return "an Archery Range" if kind == "ranged" else "a Barracks"


## The cloth colour a flag of this kind has when no flag of it exists yet.
static func kind_colour(kind: String) -> String:
	return COLOURS[1] if kind == "ranged" else COLOURS[0]


# --- Making, sizing, disbanding ---------------------------------------------------

## A new flag of `kind` standing on `tile`, holding up to `size` free soldiers
## (fewer if there are fewer free ones; at least 1). Returns the flag, or {}
## with `can_create`'s reason available.
func create(kind: String, tile: Vector2i, size := 1) -> Dictionary:
	if can_create(kind) != "":
		return {}
	var f := {
		"id": next_id, "kind": kind, "tile": tile,
		"colour": free_colour(), "pending": 0,
	}
	next_id += 1
	flags.append(f)
	resize(int(f.id), clampi(size, 1, free_count(kind)))
	changed.emit()
	return f


## A new flag of `kind` on `tile` with `n` soldiers on order at a military
## building: they are already paid for and queued there (barracks.gd), and the
## flag fills as each one finishes training. It takes no free soldier. Returns
## the flag, or {} at the army cap or with no pending count.
func create_pending(kind: String, tile: Vector2i, n: int) -> Dictionary:
	n = mini(n, MAX_ARMY)
	if flags.size() >= max_armies or n <= 0:
		return {}
	var f := {
		"id": next_id, "kind": kind, "tile": tile,
		"colour": free_colour(), "pending": n,
	}
	next_id += 1
	flags.append(f)
	changed.emit()
	return f


## Soldiers of flag `id` still training (their orders are in a building's queue).
func pending_of(id: int) -> int:
	return int(flag_of(id).get("pending", 0))


## The real number of orders queued for flag `id` (a short queue corrects it).
func set_pending(id: int, n: int) -> void:
	var f := flag_of(id)
	if f.is_empty():
		return
	f["pending"] = maxi(0, n)
	changed.emit()


## Soldiers that finished training for flags (`army` is already set on them):
## each flag's pending count drops by its share. A selected flag's new men are
## marked selected, so an order given now reaches them too.
func joined(units: Array) -> void:
	var per := {}
	for u in units:
		var id := int(u.get("army", 0))
		if id != 0:
			per[id] = int(per.get(id, 0)) + 1
	if per.is_empty():
		return
	for id in per:
		var f := flag_of(int(id))
		if not f.is_empty():
			f["pending"] = maxi(0, int(f.get("pending", 0)) - int(per[id]))
	refresh_selection()
	changed.emit()


## Orders for flag `id` were cancelled by the building (it was demolished, and
## its queue refunded): drop its pending count by `n` soldiers. A flag with no
## men left and nothing on order goes.
func orders_cancelled(id: int, n: int) -> void:
	var f := flag_of(id)
	if f.is_empty() or n <= 0:
		return
	f["pending"] = maxi(0, int(f.get("pending", 0)) - n)
	sync()
	changed.emit()


## Brings flag `id` up or down to `n` soldiers. Taking soldiers picks the free
## ones nearest the flag; releasing soldiers frees the ones furthest from it
## (they go back to defending the town where they stand). 0 disbands. Returns
## the size it really has.
func resize(id: int, n: int) -> int:
	var f := flag_of(id)
	if f.is_empty():
		return 0
	if n <= 0:
		disband(id)
		return 0
	var have := units_in(army, id).size()
	n = mini(n, MAX_ARMY)
	if n > have:
		var want := mini(n - have, free_count(str(f.kind)))
		var pool: Array = free_units(str(f.kind))
		pool.sort_custom(func(a, b):
			return a.pos.distance_to(center_of(f.tile)) < b.pos.distance_to(center_of(f.tile)))
		for i in want:
			_take(pool[i], id)
	elif n < have:
		var pool: Array = units_in(army, id)
		pool.sort_custom(func(a, b):
			return a.pos.distance_to(center_of(f.tile)) > b.pos.distance_to(center_of(f.tile)))
		for i in have - n:
			_release(pool[i])
	changed.emit()
	return count_of(id)


func disband(id: int) -> void:
	for u in soldiers_of(id):
		_release(u)
	for i in flags.size():
		if int(flags[i].id) == id:
			flags.remove_at(i)
			break
	if selected_id == id:
		selected_id = 0
		army.clear_selection()
	changed.emit()


## The flag rides with its army: once it has been ordered anywhere, its tile
## follows the soldiers' centre (a marching flag you cannot click would be no
## use). Called every town frame; cheap (a handful of flags).
func follow() -> void:
	for f in flags:
		var list := units_in(army, int(f.id))
		if list.is_empty():
			continue
		var marching := list.any(func(u): return u.order != "idle" or army.is_moving(u))
		if not marching:
			continue
		var sum := Vector2.ZERO
		for u in list:
			sum += u.pos
		var t: Vector2i = army.tile_at(sum / float(list.size()))
		if t != f.tile:
			f.tile = t
			changed.emit()


# --- Selection --------------------------------------------------------------------

func select(id: int) -> void:
	if id == selected_id:
		if id == 0:
			for s in sources:
				if is_instance_valid(s) and not s.selected_units().is_empty():
					s._select([], false)   # stray selection with no flag: clear it anyway
		return
	selected_id = id
	for s in sources:
		if is_instance_valid(s):
			s._select(units_in(s, id), false)
	changed.emit()


func clear_selection() -> void:
	select(0)


## Re-mark the selected flag's soldiers in every map (after the view switches
## or soldiers move between maps).
func refresh_selection() -> void:
	if selected_id == 0:
		return
	for s in sources:
		if is_instance_valid(s):
			s._select(units_in(s, selected_id), false)


func selected() -> Dictionary:
	return flag_of(selected_id)


func selected_units() -> Array:
	return soldiers_of(selected_id)


## Q / E: the next flag of `kind` (wrapping), selected. Returns its id (0 if
## there is no army of that kind).
func cycle(kind: String) -> int:
	var mine: Array = flags.filter(func(f): return str(f.kind) == kind)
	if mine.is_empty():
		clear_selection()
		return 0
	var at := -1
	for i in mine.size():
		if int(mine[i].id) == selected_id:
			at = i
			break
	if at < 0:
		select(int(mine[0].id))
	else:
		select(int(mine[(at + 1) % mine.size()].id))
	return selected_id


## The flag whose icon is within `reach` (px) of world point `p`, or {}.
func flag_at(p: Vector2, reach := 9.0) -> Dictionary:
	var best := {}
	var best_d := reach
	for f in flags:
		var d: float = center_of(f.tile).distance_to(p)
		if d <= best_d:
			best_d = d
			best = f
	return best


## The flag whose soldiers inside army node `node` stand within `reach` of `p`
## (the dungeon view: the flag is drawn at their middle).
func flag_at_in(node: Node2D, p: Vector2, reach := 11.0) -> Dictionary:
	var best := {}
	var best_d := reach
	for f in flags:
		var list: Array = units_in(node, int(f.id))
		if list.is_empty():
			continue
		var sum := Vector2.ZERO
		for u in list:
			sum += u.pos
		var d: float = (sum / float(list.size())).distance_to(p)
		if d <= best_d:
			best_d = d
			best = f
	return best


static func center_of(t: Vector2i) -> Vector2:
	return Vector2(t * 16) + Vector2(8, 8)


## The size the ring drag at `px` (world pixels from the flag) asks for: the
## ring's area grows with the square, so 0 (disband) is a small ring and the
## numbers climb quickly outwards. 10 px = 0, 17 = 1, 24 = 4, 38 = 16, 45 = 25.
func size_for_distance(px: float) -> int:
	return maxi(0, roundi(pow(maxf(0.0, px - 10.0) / 7.0, 2.0)))


## The ring radius (world px) for a flag of `n` soldiers (0 = the disband ring).
static func ring_radius(n: int) -> float:
	return 10.0 + 7.0 * sqrt(float(maxi(n, 0)))


# --- Keeping up with deaths and new soldiers --------------------------------------

func _take(u: Dictionary, id: int) -> void:
	u["army"] = id
	# A soldier that was defending the town on its own now waits for orders.
	u.order = "idle"
	u.target = 0
	u.auto = false
	u.defending = false
	u.path.clear()
	u.path_modes.clear()
	u.goal = army.tile_of(u)
	u.guard = army.tile_of(u)


func _release(u: Dictionary) -> void:
	u["army"] = 0
	u.selected = false
	u.order = "idle"
	u.target = 0
	u.auto = false
	u.defending = false
	u.guard = army.tile_of(u)
	u.guard_elevated = bool(u.get("elevated", false))


func _on_unit_died(u: Dictionary) -> void:
	var id := int(u.get("army", 0))
	if id == 0:
		return
	sync()
	changed.emit()


func _on_soldiers_changed(_count: int) -> void:
	# Moving a soldier between maps looks like "no soldier left" for a frame
	# (the town lets go before the dungeon takes hold), so only deaths drop a
	# flag; this just keeps the counts fresh.
	sync(false)


## Drops every flag whose army has no living soldier left and nothing on order
## (drop_empty = false: leave empty flags alone, for the one frame a soldier
## spends between maps).
func sync(drop_empty := true) -> void:
	if not drop_empty:
		changed.emit()
		return
	var gone: Array = []
	for f in flags:
		if count_of(int(f.id)) <= 0 and pending_of(int(f.id)) <= 0:
			gone.append(int(f.id))
	for id in gone:
		if selected_id == id:
			selected_id = 0
			army.clear_selection()
		for i in flags.size():
			if int(flags[i].id) == id:
				flags.remove_at(i)
				break
	if not gone.is_empty():
		changed.emit()


# --- Save (version 14) ------------------------------------------------------------

## The flags only: membership lives on each soldier's own "army" field, so the
## army's own save already carries who is in what. A flag with men still on
## order is saved too, with its pending count (version 14).
func save_state() -> Dictionary:
	var list := []
	for f in flags:
		if count_of(int(f.id)) <= 0 and pending_of(int(f.id)) <= 0:
			continue
		list.append({"id": int(f.id), "kind": str(f.kind), "tile": f.tile, "colour": str(f.colour),
			"pending": pending_of(int(f.id))})
	return {"flags": list, "next": next_id}


## A version 12 save has no "flags": every soldier is free (their units carry
## no "army" field and read as 0). A version 13 flag has no "pending" and reads
## as 0 (nothing on order).
func load_state(s: Dictionary) -> void:
	flags.clear()
	selected_id = 0
	next_id = int(s.get("next", 1))
	for f in s.get("flags", []):
		if not (f is Dictionary and f.get("kind") is String and f.get("tile") is Vector2i):
			continue
		var id := int(f.get("id", next_id))
		# A flag whose soldiers are all inside a dungeon has no town units yet
		# (dungeon worlds load after this), so the saved list is trusted.
		var col := str(f.get("colour", ""))
		if col == "":
			col = free_colour()   # (a hand-edited save without one: the next free colour)
		flags.append({"id": id, "kind": str(f.kind), "tile": f.tile,
			"colour": col, "pending": int(f.get("pending", 0))})
		next_id = maxi(next_id, id + 1)
	changed.emit()
	split_oversized()


## A save made when one army held more than MAX_ARMY soldiers (a version 14
## file could hold 20 in one flag) loads as several armies of the same kind,
## MAX_ARMY each, while there are fewer than max_armies flags; any soldiers
## left over load free (they defend the town on their own, exactly as released
## ones do). No soldier is ever lost: only each unit's own "army" id changes
## and every other field (HP, rank, XP, position) stays. The new flags take the
## first free colour and a walkable tile next to the old flag. Called at the
## end of load_state for the town, and again by main.apply_save once the
## dungeon worlds are loaded (a flag's soldiers can be down there).
func split_oversized() -> void:
	var moved := false
	for f in flags.duplicate():
		var id := int(f.id)
		if flag_of(id).is_empty():
			continue
		while count_of(id) > MAX_ARMY:
			var pool: Array = soldiers_of(id)
			# the soldiers furthest from the flag go to the new army (or free)
			pool.sort_custom(func(a, b):
				return a.pos.distance_to(center_of(f.tile)) > b.pos.distance_to(center_of(f.tile)))
			var spare := pool.size() - MAX_ARMY
			if flags.size() >= max_armies:
				for i in spare:
					pool[i]["army"] = 0
					pool[i].selected = false
				moved = true
				break
			var nf := {"id": next_id, "kind": str(f.kind), "tile": _free_tile_near(f.tile),
				"colour": free_colour(), "pending": 0}
			next_id += 1
			flags.append(nf)
			for i in mini(MAX_ARMY, spare):
				pool[i]["army"] = int(nf.id)
			moved = true
	if moved:
		if selected_id != 0 and count_of(selected_id) == 0:
			selected_id = 0
		changed.emit()


## A walkable tile as near `t` as the scan finds (a real spot for a flag split
## out of an old save); `t` itself if the whole ring is solid.
func _free_tile_near(t: Vector2i) -> Vector2i:
	if army == null:
		return t
	for r in range(1, 7):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var c := t + Vector2i(dx, dy)
				if army.walkable(c):
					return c
	return t
