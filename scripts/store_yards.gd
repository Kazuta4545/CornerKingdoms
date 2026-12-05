class_name StoreYards
extends RefCounted
## The piles in the four corner pens of the 2x2 Storehouse (village mode): one
## pile per resource (Food, Wood, Stone, Gold), each one following THAT
## Storehouse's own share of the realm's stock. Looks only: nothing here changes
## a number.
##
## Share rule: the stock fills `base_storage` first, then every building with
## "storage" in build order (by building id). A building holds `storage x
## storage_mult` (Granary). Its share of one resource = clamp(stock - what
## everything before it holds, 0, its capacity); stock above the whole cap
## shows as all full. Buildings without "yard": true (the legacy Small
## storehouse) hold their share too but draw no piles.
##
## Steps: empty + STEPS fill levels per pile (art: piles/<resource>_<1-5>.png).
## step = 0 when the share is under 1 unit, else ceil(share / capacity x STEPS)
## limited to 1..STEPS: one unit already shows a little, STEPS = completely full.

const STEPS := 5
const DIR := "res://assets/sprites/piles/"
## The 4 pens sit in the 4 corners of the 32 x 32 Storehouse (Food bottom-left,
## Wood bottom-right, Stone top-left, Gold top-right). PAD_X = the heap sprite's
## left edge, PILE_Y = its top edge (9 x 9 heaps; tools/make_sprites.py has the
## same corners).
const PAD_X := [2, 22, 2, 22]
const PILE_DX := 0
const PILE_Y := [22, 22, 2, 2]


## {town index: {building id: {"cap": float, "share": {resource: float}}}} for
## every building with storage in `towns` (main.towns), in the order above.
static func shares(towns: Array) -> Dictionary:
	var out := {}
	if towns.is_empty():
		return out
	var e0: Economy = towns[0].economy
	if e0.base_storage < 0.0:
		return out   # no caps in the data: nothing to fill
	var left := {}
	for r in e0.resources.ids:
		left[r] = maxf(e0.resources.get_amount(r) - e0.base_storage, 0.0)
	for t in towns:
		out[t.index] = {}
		var ids: Array = t.model.buildings_view().keys()
		ids.sort()
		for id in ids:
			var type: Dictionary = t.catalog.get_type(str(t.model.get_building(id).type))
			var cap: float = float(type.get("storage", 0)) * float(t.economy.storage_mult)
			if cap <= 0.0:
				continue
			var share := {}
			for r in left:
				var s: float = minf(float(left[r]), cap)
				share[r] = s
				left[r] = float(left[r]) - s
			out[t.index][id] = {"cap": cap, "share": share}
	return out


## 0 (empty) .. STEPS for `share` of a pile that holds at most `cap`.
static func step_of(share: float, cap: float) -> int:
	if cap <= 0.0 or share < 1.0:
		return 0
	return clampi(ceili(share / cap * STEPS - 0.000001), 1, STEPS)


## The piles of one city: [{"id": building id, "res": resource, "step": 1..STEPS,
## "at": top-left of the pile sprite in world px}], empty piles left out.
## `city` = that city's entry of shares().
static func piles(model: GridModel, catalog: BuildingCatalog, resource_ids: Array, city: Dictionary) -> Array:
	var out := []
	for id in city:
		var info: Dictionary = model.get_building(id)
		if info.is_empty() or not catalog.get_type(str(info.type)).get("yard", false):
			continue
		var cap: float = float(city[id].cap)
		for k in mini(resource_ids.size(), PAD_X.size()):
			var res := str(resource_ids[k])
			var step: int = step_of(float(city[id].share.get(res, 0.0)), cap)
			if step > 0:
				out.append({"id": id, "res": res, "step": step,
					"at": Vector2(info.origin * 16) + Vector2(PAD_X[k] + PILE_DX, PILE_Y[k])})
	return out
