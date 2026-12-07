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

const MAX_ARMIES := 4
## Flag cloth colours, one per army, in the order they were made.
const COLOURS := ["c2493a", "3f6fd8", "4f9c46", "c9a227"]
const PLURAL := {"melee": "Shieldmen", "ranged": "Archers"}

var army: Node2D                  ## army.gd: where the soldiers are
var model: GridModel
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
	army.unit_died.connect(_on_unit_died)
	army.soldiers_changed.connect(_on_soldiers_changed)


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


## The living soldiers of flag `id`.
func soldiers_of(id: int) -> Array:
	if id == 0:
		return []
	return army.soldiers().filter(func(u): return int(u.get("army", 0)) == id)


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
	return count_of(id) + free_count(str(f.kind))


## The colour of flag `id` (a name in the flag art and the corner icon).
func colour_of(id: int) -> String:
	var f := flag_of(id)
	return str(f.get("colour", COLOURS[0]))


## "" if a flag of `kind` can be made now, else why not.
func can_create(kind: String) -> String:
	if flags.size() >= max_armies:
		return "At most %d armies" % max_armies
	if free_count(kind) <= 0:
		return "No free %s: train some at a Barracks" % label(kind).to_lower()
	return ""


# --- Making, sizing, disbanding ---------------------------------------------------

## A new flag of `kind` standing on `tile`, holding up to `size` free soldiers
## (fewer if there are fewer free ones; at least 1). Returns the flag, or {}
## with `can_create`'s reason available.
func create(kind: String, tile: Vector2i, size := 1) -> Dictionary:
	if can_create(kind) != "":
		return {}
	var f := {
		"id": next_id, "kind": kind, "tile": tile,
		"colour": COLOURS[(next_id - 1) % COLOURS.size()],
	}
	next_id += 1
	flags.append(f)
	resize(int(f.id), clampi(size, 1, free_count(kind)))
	changed.emit()
	return f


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
	var have := count_of(id)
	if n > have:
		var want := mini(n - have, free_count(str(f.kind)))
		var pool: Array = free_units(str(f.kind))
		pool.sort_custom(func(a, b):
			return a.pos.distance_to(center_of(f.tile)) < b.pos.distance_to(center_of(f.tile)))
		for i in want:
			_take(pool[i], id)
	elif n < have:
		var pool: Array = soldiers_of(id)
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
		var list := soldiers_of(int(f.id))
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
		return
	selected_id = id
	army._select(soldiers_of(id), false)


func clear_selection() -> void:
	select(0)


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


static func center_of(t: Vector2i) -> Vector2:
	return Vector2(t * 16) + Vector2(8, 8)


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
	sync()


## Drops every flag whose army has no living soldier left.
func sync() -> void:
	var gone: Array = []
	for f in flags:
		if count_of(int(f.id)) <= 0:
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


# --- Save (version 13) ------------------------------------------------------------

## The flags only: membership lives on each soldier's own "army" field, so the
## army's own save already carries who is in what.
func save_state() -> Dictionary:
	var list := []
	for f in flags:
		if count_of(int(f.id)) <= 0:
			continue
		list.append({"id": int(f.id), "kind": str(f.kind), "tile": f.tile, "colour": str(f.colour)})
	return {"flags": list, "next": next_id}


## A version 12 save has no "flags": every soldier is free (their units carry
## no "army" field and read as 0).
func load_state(s: Dictionary) -> void:
	flags.clear()
	selected_id = 0
	next_id = int(s.get("next", 1))
	for f in s.get("flags", []):
		if not (f is Dictionary and f.get("kind") is String and f.get("tile") is Vector2i):
			continue
		var id := int(f.get("id", next_id))
		var live: int = army.soldiers().filter(func(u): return int(u.get("army", 0)) == id).size()
		if live <= 0:
			continue
		flags.append({"id": id, "kind": str(f.kind), "tile": f.tile,
			"colour": str(f.get("colour", COLOURS[(id - 1) % COLOURS.size()]))})
		next_id = maxi(next_id, id + 1)
	changed.emit()
