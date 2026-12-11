extends RefCounted
## Building hit points (raids + biomes chat). Numbers from data/buildings.json:
##   per building "hp"       max HP (no "hp" = indestructible: Road, Pond)
##   "building_hp": {"regen_after": 8, "regen_every": 2, "regen_amount": 1}
## A building that no enemy has hit for regen_after seconds heals regen_amount
## HP every regen_every seconds. 0 HP = destroyed: removed from the grid with
## no refund (GridModel.remove_at, so paths re-open like a demolish). The
## Keep falling emits keep_fell. Ticked by main._process, so pause stops it.
## Techs: hp_mult (Masonry) raises every max HP and heals the difference;
## regen_mult (Repair Crews) divides regen_every.

signal damaged(id: int, hp: int, max_hp: int)
signal destroyed(id: int, info: Dictionary)
signal keep_fell

var model: GridModel
var catalog: BuildingCatalog
var regen_after := 8.0
var regen_every := 2.0
var regen_amount := 1
var hp_mult := 1.0
var regen_mult := 1.0
var time := 0.0
## Optional: func(building id) -> int, a max HP that is not the type's own
## (construction.gd: a building site has its target's HP scaled down). 0 = no
## override, use the type's "hp". hp_mult applies to it too.
var max_hook: Callable = Callable()
## id -> {"hp": int, "max": int, "last_hit": float, "regen_t": float, "flash": int}
var state: Dictionary = {}


func _init(p_model: GridModel, p_catalog: BuildingCatalog) -> void:
	model = p_model
	catalog = p_catalog
	var d: Dictionary = catalog.raw.get("building_hp", {}) if catalog.raw is Dictionary else {}
	regen_after = float(d.get("regen_after", regen_after))
	regen_every = float(d.get("regen_every", regen_every))
	regen_amount = int(d.get("regen_amount", regen_amount))
	model.building_placed.connect(_on_placed)
	model.building_removed.connect(_on_removed)
	for id in model.get_all_buildings():
		_on_placed(id)


## Max HP of a type with today's techs (0 = indestructible).
func max_for(type_id: String) -> int:
	var base := int(catalog.get_type(type_id).get("hp", 0))
	if base <= 0:
		return 0
	return base if hp_mult == 1.0 else maxi(1, roundi(base * hp_mult))


## Max HP of building `id` with today's techs (0 = indestructible): the
## max_hook's answer when it has one (a building site), else its type's hp.
func max_of_building(id: int) -> int:
	var base := 0
	if max_hook.is_valid():
		base = int(max_hook.call(id))
	if base <= 0:
		base = int(catalog.get_type(str(model.get_building(id).get("type", ""))).get("hp", 0))
	if base <= 0:
		return 0
	return base if hp_mult == 1.0 else maxi(1, roundi(base * hp_mult))


func _on_placed(id: int) -> void:
	var m := max_of_building(id)
	if m > 0:
		state[id] = {"hp": m, "max": m, "last_hit": -999.0, "regen_t": 0.0, "flash": 0}


func _on_removed(id: int, _info: Dictionary) -> void:
	state.erase(id)


func has_hp(id: int) -> bool:
	return state.has(id)


func hp_of(id: int) -> int:
	return int(state[id].hp) if state.has(id) else 0


func max_of(id: int) -> int:
	return int(state[id].max) if state.has(id) else 0


func is_damaged(id: int) -> bool:
	return state.has(id) and state[id].hp < state[id].max


## An enemy hits building `id` for `amount`. Returns true if it was destroyed.
func damage(id: int, amount: int) -> bool:
	if not state.has(id) or amount <= 0:
		return false
	var s: Dictionary = state[id]
	s.hp = maxi(0, int(s.hp) - amount)
	s.last_hit = time
	s.regen_t = 0.0
	s.flash = 2
	damaged.emit(id, s.hp, s.max)
	if s.hp > 0:
		return false
	var info := model.get_building(id)
	var keep: bool = catalog.get_type(str(info.type)).get("keep", false)
	model.remove_at(info.origin, {"destroyed": true})   # grid, nav, economy, walkers follow
	destroyed.emit(id, info)
	if keep:
		keep_fell.emit()
	return true


## Seconds between regen steps with today's techs.
func regen_interval() -> float:
	return regen_every / regen_mult if regen_mult != 1.0 else regen_every


func tick(delta: float) -> void:
	time += delta
	var every := regen_interval()
	for id in state:
		var s: Dictionary = state[id]
		if s.flash > 0:
			s.flash -= 1
		if s.hp >= s.max or time - s.last_hit < regen_after:
			s.regen_t = 0.0
			continue
		s.regen_t += delta
		while s.regen_t >= every and s.hp < s.max:
			s.regen_t -= every
			s.hp = mini(s.max, s.hp + regen_amount)


## Masonry: every max HP is rescaled; each building gains (or loses) the
## difference, staying between 1 and its new max.
func set_hp_mult(k: float) -> void:
	hp_mult = k
	for id in state:
		var s: Dictionary = state[id]
		var m := max_of_building(id)
		s.hp = clampi(int(s.hp) + (m - int(s.max)), 1, m)
		s.max = m


func set_regen_mult(k: float) -> void:
	regen_mult = k


## {id: [hp, seconds since last hit]} for the save (full-HP buildings left out).
func save_state() -> Dictionary:
	var out := {}
	for id in state:
		var s: Dictionary = state[id]
		if s.hp < s.max:
			out[id] = [int(s.hp), time - float(s.last_hit), float(s.regen_t)]
	return out


func load_state(d: Dictionary) -> void:
	for k in d:
		var id := int(k)
		if not state.has(id):
			continue
		var v: Array = d[k]
		var s: Dictionary = state[id]
		s.hp = clampi(int(v[0]), 1, int(s.max))
		s.last_hit = time - float(v[1])
		s.regen_t = float(v[2]) if v.size() > 2 else 0.0
