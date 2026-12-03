extends Node
## Per-city shop unlocks (village mode). Every city has the same buildings,
## but some start locked; each unlocks when THAT city meets its goal
## (data/quests.json "unlocks", e.g. Market after 2 Farms there) and stays
## unlocked (town.shop_unlocked) even if the buildings go again. Quest
## rewards can also unlock a building in one city or in every city
## (`realm`, also for cities founded later).
##
## Goal format (also used by quests.gd):
##   {"type": "build", "building": id, "count": n}   n of that type standing here
##   {"type": "cave", "count": n}                    n caves of this city cleared
##   {"type": "camp", "count": n}                    n camps of this city won
##   {"all": [goal, goal...]}                        every one of them

signal unlocked(town_index: int, id: String)

const DEFAULT_PATH := "res://data/quests.json"

var main: Node
var village: Node
var rules: Array = []           ## [{id, text, goal}]
var realm: Dictionary = {}      ## building id -> true: unlocked in every city


func setup(p_main: Node, p_village: Node, path := DEFAULT_PATH) -> void:
	main = p_main
	village = p_village
	name = "Shop"
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if d is Dictionary and d.get("unlocks") is Array:
		for r in d.unlocks:
			if r is Dictionary and r.has("id") and r.has("goal"):
				rules.append(r)
	else:
		push_error("shop: could not read %s" % path)


func rule_for(id: String) -> Dictionary:
	for r in rules:
		if str(r.id) == id:
			return r
	return {}


func is_unlocked(t: RefCounted, id: String) -> bool:
	return rule_for(id).is_empty() or realm.has(id) or t.shop_unlocked.has(id)


## {building id: "goal text"} for the locked buildings of city `t`.
func locked_ids(t: RefCounted) -> Dictionary:
	var out := {}
	for r in rules:
		if not is_unlocked(t, str(r.id)):
			out[str(r.id)] = str(r.get("text", "Locked"))
	return out


## Unlocks every goal city `t` now meets. `quiet` = no message (start, load).
func evaluate(t: RefCounted, quiet := false) -> void:
	var any := false
	for r in rules:
		var id := str(r.id)
		if is_unlocked(t, id) or not goal_met(t, r.goal):
			continue
		t.shop_unlocked[id] = true
		any = true
		if not quiet:
			_announce(t, id)
	if any and t == main.town:
		refresh()


## Quest reward: unlock `id` in city `t`, or everywhere when `everywhere`.
func unlock(t: RefCounted, id: String, everywhere := false) -> void:
	if everywhere:
		if realm.has(id):
			return
		realm[id] = true
	elif is_unlocked(t, id):
		return
	else:
		t.shop_unlocked[id] = true
	_announce(t, id, everywhere)
	refresh()


func _announce(t: RefCounted, id: String, everywhere := false) -> void:
	var nm: String = main.catalog.get_type(id).get("name", id)
	var where: String = "every city" if everywhere else str(t.map_data.get("name", t.map_id))
	main.show_message("%s unlocked in %s" % [nm, where], main.NEWS_SECONDS)
	unlocked.emit(t.index, id)
	village.emit_event("unlock", {"town": t.index, "id": id})


## True when every rule is unlocked in city `t` (Shopkeeper achievement).
func all_unlocked(t: RefCounted) -> bool:
	return locked_ids(t).is_empty()


func goal_met(t: RefCounted, g: Dictionary) -> bool:
	return goal_count(t, g) >= goal_need(g)


static func goal_need(g: Dictionary) -> int:
	if g.has("all"):
		return g.all.size()
	return int(g.get("count", 1))


## Progress of goal `g` in city `t` (for "all": how many parts are met).
func goal_count(t: RefCounted, g: Dictionary) -> int:
	if g.has("all"):
		var n := 0
		for p in g.all:
			if goal_met(t, p):
				n += 1
		return n
	match str(g.get("type", "")):
		"build":
			return t.model.count_by_type(str(g.get("building", "")))
		"cave":
			return t.caves.cleared_count()
		"camp":
			return t.camps.won_count() if t.get("camps") else 0
	return 0


## {building id: "Research <tech>"} for buildings whose tech isn't done yet
## (skill tree: Gate, Watchtower). The same in every city. Not part of
## locked_ids(), so the Shopkeeper achievement keeps its old meaning.
func tech_locks() -> Dictionary:
	var out := {}
	for bt in main.catalog.types + main.catalog.extra_types:
		var why: String = main.research.lock_reason(bt) if main.get("research") else ""
		if why != "":
			out[str(bt.id)] = why
	return out


## Show the shop of the city on screen.
func refresh() -> void:
	if main.toolbar and main.town:
		var locks := locked_ids(main.town)
		locks.merge(tech_locks())
		main.toolbar.set_locked(locks)


func save_state(t: RefCounted) -> Array:
	var ids: Array = t.shop_unlocked.keys()
	ids.sort()
	return ids


func load_town(t: RefCounted, list) -> void:
	t.shop_unlocked.clear()
	if list is Array:
		for id in list:
			t.shop_unlocked[str(id)] = true
