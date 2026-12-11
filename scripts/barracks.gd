class_name Barracks
extends RefCounted
## Training queues, one per Barracks building (any building whose data has
## "trains": [unit training ids]). Training definitions come from
## data/units.json "parties"; each new queue order produces one soldier.
##
## Queueing an order pays its cost at once and holds `count` population
## (economy.reserved) so the town can't over-commit. The first order in each
## queue trains for train_seconds; then its soldier appears on free tiles
## next to the Barracks (reserved -> soldier). At most army.queue_max orders
## wait per Barracks. Training pauses while the town is out of Food, like
## every other building that doesn't make Food. Demolishing a Barracks gives
## back the full cost of everything still in its queue.

signal trained(building_id: int, units: Array)

var model: GridModel
var catalog: BuildingCatalog
var economy: Economy
var army: Node2D                 ## army.gd
var armies: Armies               ## optional: flags drop their pending when a queue is cancelled
var queues: Dictionary = {}      ## building id -> [{"party": unit id, "left": seconds, ...}]
var speed := 1.0                 ## training speed (Drill Yard tech); 1.0 = as before
## The pull is the only way to get soldiers, and one flag holds at most this
## many: a drag of MAX_ARMY queues MAX_ARMY orders, where the AI's own queues
## stay at 3. It follows Armies.MAX_ARMY, so the two can never drift apart.
const PULL_MAX := Armies.MAX_ARMY


func _init(p_model: GridModel, p_catalog: BuildingCatalog, p_economy: Economy, p_army: Node2D) -> void:
	model = p_model
	catalog = p_catalog
	economy = p_economy
	army = p_army
	model.building_removed.connect(_on_removed)


func is_barracks(id: int) -> bool:
	var info := model.get_building(id)
	return not info.is_empty() and catalog.get_type(info.type).has("trains")


func trainable(id: int) -> Array:
	if not is_barracks(id):
		return []
	var out := []
	for pid in catalog.get_type(model.get_building(id).type).trains:
		var p: Dictionary = army.party_def(str(pid))
		if not p.is_empty():
			out.append(p)
	return out


func queue_of(id: int) -> Array:
	return queues.get(id, [])


## "" if party `party_id` can be queued at building `id` now, else why not.
## A building trains the kinds in its "trains" list only (Barracks: Shieldmen;
## Archery Range: Archers), so the panel and the API agree.
func can_train(id: int, party_id: String, pull := false) -> String:
	if not is_barracks(id):
		return "Not a Barracks"
	var type := catalog.get_type(str(model.get_building(id).type))
	var trains: Array = type.get("trains", [])
	if not trains.has(party_id):
		var kinds: Array = trains.map(func(k): return str(Armies.PLURAL.get(str(k), str(k))))
		return "%s trains %s only" % [str(type.get("name", "This building")), " and ".join(kinds)]
	var p: Dictionary = army.party_def(party_id)
	if p.is_empty():
		return "Unknown party"
	var qmax: int = PULL_MAX if pull else army.queue_max
	if queue_of(id).size() >= qmax:
		return "Queue full (%d/%d)" % [queue_of(id).size(), qmax]
	var n := int(p.get("count", 1))
	if economy.pop_used() + n > economy.population_capacity():
		return "Need a House (pop %d/%d)" % [economy.pop_used(), economy.population_capacity()]
	if not economy.resources.can_afford(p.cost):
		return "Need " + economy.amounts_text(economy.resources.missing(p.cost))
	return ""


func enqueue(id: int, party_id: String, army_id := 0, pull := false) -> String:
	var why := can_train(id, party_id, pull)
	if why != "":
		return why
	var p: Dictionary = army.party_def(party_id)
	economy.resources.spend(p.cost)
	economy.reserved += int(p.get("count", 1))
	if not queues.has(id):
		queues[id] = []
	queues[id].append({"party": party_id, "left": float(p.get("train_seconds", 10)),
		"count": int(p.get("count", 1)), "cost": Dictionary(p.cost).duplicate(true),
		"army": army_id})
	economy.resources.changed.emit()   # Pop on the stock bar changed
	return ""


## How many one-order soldiers `party_id` can be queued at `id` right now: free
## queue slots, House room and what the stock pays for, whichever runs out
## first. This is the drag's maximum for a flag pulled out of the building.
func accept_cap(id: int, party_id: String) -> int:
	if not is_barracks(id):
		return 0
	if not Array(catalog.get_type(str(model.get_building(id).type)).get("trains", [])).has(party_id):
		return 0
	var p: Dictionary = army.party_def(party_id)
	if p.is_empty():
		return 0
	var slots: int = PULL_MAX - queue_of(id).size()
	if slots <= 0:
		return 0
	var per := maxi(1, int(p.get("count", 1)))
	var room := floori(float(economy.population_capacity() - economy.pop_used()) / float(per))
	if room <= 0:
		return 0
	var afford := 1 << 30
	for r in p.cost:
		var c := float(p.cost[r])
		if c > 0.0:
			afford = mini(afford, int(floor(float(economy.resources.stock.get(str(r), 0.0)) / c)))
	return maxi(0, mini(slots, mini(room, afford)))


## Why the drag stopped at `accept_cap`: the first limit that runs out (the same
## order can_train asks: queue, House room, stock), in the panel's words.
func cap_reason(id: int, party_id: String) -> String:
	if not is_barracks(id):
		return "Not a military building"
	var trains: Array = catalog.get_type(str(model.get_building(id).type)).get("trains", [])
	if not trains.has(party_id):
		var kinds: Array = trains.map(func(k): return str(Armies.PLURAL.get(str(k), str(k))))
		return "%s trains %s only" % [str(catalog.get_type(str(model.get_building(id).type)).get("name", "This building")), " and ".join(kinds)]
	var p: Dictionary = army.party_def(party_id)
	if p.is_empty():
		return "Unknown party"
	var slots: int = PULL_MAX - queue_of(id).size()
	if slots <= 0:
		return "Queue full (%d/%d)" % [queue_of(id).size(), PULL_MAX]
	var per := maxi(1, int(p.get("count", 1)))
	var room := floori(float(economy.population_capacity() - economy.pop_used()) / float(per))
	if room <= 0:
		return "Need a House (pop %d/%d)" % [economy.pop_used(), economy.population_capacity()]
	var afford := 1 << 30
	for r in p.cost:
		var c := float(p.cost[r])
		if c > 0.0:
			afford = mini(afford, int(floor(float(economy.resources.stock.get(str(r), 0.0)) / c)))
	if afford <= 0:
		return "Need " + economy.amounts_text(economy.resources.missing(p.cost))
	var cap := mini(slots, mini(room, afford))
	if slots == cap:
		return "Queue room: %d more (max %d)" % [cap, PULL_MAX]
	if room == cap:
		return "House room: %d more (pop %d/%d)" % [cap, economy.pop_used(), economy.population_capacity()]
	return "Stock pays for %d more: %s each" % [cap, economy.amounts_text(p.cost)]


## Queue `n` orders of `party_id` at `id`, all belonging to flag `army_id` (the
## men join it as they finish). Returns how many were really queued: the panel's
## own can_train decides each one, so a shortage stops it with the same reasons.
func enqueue_pull(id: int, party_id: String, n: int, army_id: int) -> int:
	var made := 0
	for i in n:
		if enqueue(id, party_id, army_id, true) != "":
			break
		made += 1
	return made


## Every still-queued order of flag `army_id`, wherever it waits, cancelled and
## refunded exactly as a demolished Barracks refunds its queue (the panel's
## cancel path). Returns the number of orders refunded.
func cancel_army(army_id: int) -> int:
	if army_id == 0:
		return 0
	var n := 0
	for id in queues.keys():
		var keep: Array = []
		for item in queues[id]:
			if int(item.get("army", 0)) == army_id:
				_refund(item)
				n += 1
			else:
				keep.append(item)
		queues[id] = keep
	if n > 0:
		economy.resources.changed.emit()
	return n


func tick(delta: float) -> void:
	if economy.is_hungry():
		return
	for id in queues.keys():
		var q: Array = queues[id]
		if q.is_empty():
			continue
		q[0].left -= delta if speed == 1.0 else delta * speed
		if q[0].left <= 0.0:
			q[0].left = 0.0
			var p: Dictionary = army.party_def(q[0].party)
			# Older saves did not store a queue count; those queued orders were
			# three-soldier parties and finish with their original output.
			var n := int(q[0].get("count", 3))
			var units: Array = army.spawn_party(str(p.unit), n, door_of(id))
			if units.is_empty():
				continue   # no room right now: try again next frame
			var aid := int(q[0].get("army", 0))
			if aid != 0:
				for u in units:
					u["army"] = aid
			q.pop_front()
			economy.reserved -= n
			economy.resources.changed.emit()
			trained.emit(id, units)


## Walkable tile next to the Barracks, below it if possible.
func door_of(id: int) -> Vector2i:
	var info := model.get_building(id)
	var below: Vector2i = info.origin + Vector2i(0, info.size.y)
	for c in [below, below + Vector2i(1, 0), info.origin + Vector2i(info.size.x, 0),
			info.origin + Vector2i(-1, 0), info.origin + Vector2i(0, -1)]:
		if army.walkable(c):
			return c
	return below


## Soldiers still queued at building `id`. The panel's queue line and its status
## line both count through this, so the two can never drift apart.
func queued_count(id: int) -> int:
	var n := 0
	for item in queue_of(id):
		n += int(item.get("count", 3))
	return n


## The panel's status line for building `id`.
func status_text(id: int) -> String:
	var nm := "Barracks"
	if model != null and is_barracks(id):
		nm = str(catalog.get_type(str(model.get_building(id).type)).get("name", nm))
	var q := queue_of(id)
	if q.is_empty():
		return "%s: drag its roof flag to recruit" % nm
	var p: Dictionary = army.party_def(q[0].party)
	var queued := queued_count(id)
	var s := "Training %s %ds (%d soldier%s queued)" % [p.get("name", q[0].party), ceili(q[0].left),
		queued, "" if queued == 1 else "s"]
	if economy.is_hungry():
		s += " paused: no Food"
	return s


func _on_removed(id: int, _info: Dictionary) -> void:
	if not queues.has(id):
		return
	var lost := {}   # flag id -> soldiers it was still waiting for
	for item in queues[id]:
		_refund(item)
		var aid := int(item.get("army", 0))
		if aid != 0:
			lost[aid] = int(lost.get(aid, 0)) + int(item.get("count", 1))
	queues.erase(id)
	if armies != null:
		for aid in lost:
			armies.orders_cancelled(int(aid), int(lost[aid]))


## Return one queued order's cost and the place it held (the same numbers the
## panel's cancel and a demolished Barracks give back).
func _refund(item: Dictionary) -> void:
	var p: Dictionary = army.party_def(item.party)
	var refund: Dictionary = item.get("cost", {})
	if refund.is_empty():
		if not item.has("count"):  # v4 saves held the old three-soldier party prices
			refund = {"food": 20, "wood": 15} if str(item.party) == "melee" else {"food": 20, "wood": 25}
		else:
			refund = p.get("cost", {})
	for r in refund:
		economy.resources.add(str(r), float(refund[r]))
	economy.reserved -= int(item.get("count", 3))
