class_name ResourceManager
extends RefCounted
## The stockpile: add, can_afford, spend. No numbers live here; the starting
## amounts come from data/buildings.json (economy.starting_stockpile).
## Amounts are floats so slow rates (0.25/s) build up; the UI shows whole numbers.

signal changed

var ids: Array[String] = []   ## resource ids in display order
var stock: Dictionary = {}    ## id -> float
## id -> storage cap (float). A resource with no entry has no cap. Gains stop
## at the cap; stock already above it (e.g. after a Storehouse is removed) is
## kept until spent.
var caps: Dictionary = {}


func _init(resource_ids: Array = [], start: Dictionary = {}) -> void:
	for id in resource_ids:
		ids.append(str(id))
		stock[str(id)] = float(start.get(id, 0))


func get_amount(id: String) -> float:
	return stock.get(id, 0.0)


## Adds `amount` (negative = take, never below 0). Gains stop at the cap.
## Returns how much was really added.
func add(id: String, amount: float) -> float:
	if not stock.has(id) or amount == 0.0:
		return 0.0
	var before: float = stock[id]
	var after := before + amount
	if amount > 0.0 and caps.has(id):
		after = maxf(before, minf(after, float(caps[id])))
	after = maxf(after, 0.0) if amount < 0.0 else after
	if after == before:
		return 0.0
	stock[id] = after
	changed.emit()
	return after - before


func get_cap(id: String) -> float:
	return float(caps.get(id, INF))


func is_full(id: String) -> bool:
	return caps.has(id) and get_amount(id) >= float(caps[id])


func can_afford(cost: Dictionary) -> bool:
	for id in cost:
		if get_amount(id) < float(cost[id]):
			return false
	return true


## All or nothing: if anything is short, nothing is taken and it returns false.
func spend(cost: Dictionary) -> bool:
	if not can_afford(cost):
		return false
	for id in cost:
		stock[id] -= float(cost[id])
	changed.emit()
	return true


## id -> whole amount still missing, for a cost the player cannot pay yet.
func missing(cost: Dictionary) -> Dictionary:
	var out := {}
	for id in cost:
		var short := float(cost[id]) - get_amount(id)
		if short > 0.0:
			out[id] = ceili(short)
	return out


func snapshot() -> Dictionary:
	return stock.duplicate()
