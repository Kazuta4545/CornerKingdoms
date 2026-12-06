extends Node
## The quest chain (village mode): one quest at a time, shown in the top-left
## panel (quest_panel.gd), from placing the Keep to growing the land 5 times
## (map_growth.gd). Data: data/quests.json "chain".
##
## Entry: {"id", "title" (fits the 140 px panel), "goal", "reward"}.
## Goals count over the city:
##   {"type": "keep"}                       the home Keep stands
##   {"type": "build", "building", "count"} that many standing, all cities
##   {"type": "train", "count"}             soldiers trained (or alive)
##   {"type": "cave", "count"}              caves cleared, all cities
##   {"type": "all_caves"}                  every cave of the land cleared (once
##                                          the land grew, that happened)
##   {"type": "grow", "count"}              the land grew that many times
##   {"type": "camp", "count"}              neutral camps won
##   {"type": "research", "count"}          techs finished
##   {"all": [goal, ...]}                   every one of them
## Reward: {"res": {resource: n}} (stops at the storage cap),
##   "unlock": [building ids] (shop, in the city on screen; "realm": true =
##   every city), "tech": "cheapest" (the cheapest tech that can start is
##   finished for free).
## Goals are counted from the game itself, so a loaded older save catches up
## at once (quietly, no rewards).

signal completed(quest: Dictionary)

const DEFAULT_PATH := "res://data/quests.json"
const CHECK_EVERY := 0.25

var main: Node
var village: Node
var chain: Array = []
var index := 0                   ## quest being worked on (chain.size() = all done)
var trained := 0                 ## soldiers trained this game
var _left := 0.0


func setup(p_main: Node, p_village: Node, path := DEFAULT_PATH) -> void:
	main = p_main
	village = p_village
	name = "Quests"
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if d is Dictionary and d.get("chain") is Array:
		chain = d.chain.filter(func(q): return q is Dictionary and q.has("goal"))
	else:
		push_error("quests: could not read %s" % path)
	village.event.connect(_on_event)


func current() -> Dictionary:
	return chain[index] if index < chain.size() else {}


func all_done() -> bool:
	return index >= chain.size()


func _on_event(n: String, data: Dictionary) -> void:
	if n == "train":
		trained += int(data.get("count", 0))
	check()


func _process(delta: float) -> void:
	_left -= GameSpeed.real_delta(delta)   # a poll rate: goals are event counts, not timers
	if _left <= 0.0:
		_left = CHECK_EVERY
		check()


## Finish every quest whose goal is met (one after another). `quiet` = no
## rewards or messages (loading an older save).
func check(quiet := false) -> void:
	while not all_done() and goal_met(current().goal):
		var q := current()
		index += 1
		if not quiet:
			_reward(q)
			completed.emit(q)
			village.emit_event("quest", {"town": main.town.index, "id": str(q.id), "all_done": all_done()})


func goal_met(g: Dictionary) -> bool:
	return goal_count(g) >= goal_need(g)


static func goal_need(g: Dictionary) -> int:
	if g.has("all"):
		return g.all.size()
	return int(g.get("count", 1))


func goal_count(g: Dictionary) -> int:
	if g.has("all"):
		return g.all.filter(func(p): return goal_met(p)).size()
	var n := 0
	match str(g.get("type", "")):
		"keep":
			return 1 if main.towns[0].territory.has_keep() else 0
		"build":
			for t in main.towns:
				n += main.catalog.count_built(t.model, str(g.get("building", "")))
		"train":
			var alive := 0
			for t in main.towns:
				alive += t.all_soldiers().size()
			return maxi(trained, alive)
		"cave":
			for t in main.towns:
				n += t.caves.cleared_count()
		"all_caves":
			if main.growth and main.growth.level > 0:
				return 1   # the land only grows once every cave is cleared
			for t in main.towns:
				if t.all_caves_cleared():
					return 1
		"grow":
			return main.growth.level if main.growth else 0
		"camp":
			for t in main.towns:
				if t.get("camps"):
					n += t.camps.won_count()
		"research":
			return main.research.done.size()
	return n


## "1/2" progress of the current quest ("" for one-step goals).
func progress_text() -> String:
	var q := current()
	if q.is_empty():
		return ""
	var need := goal_need(q.goal)
	return "%d/%d" % [mini(goal_count(q.goal), need), need] if need > 1 else ""


## "+10W 5F" / "+Research" / "+free tech" of quest `q`.
func reward_text(q: Dictionary) -> String:
	var r: Dictionary = q.get("reward", {})
	var parts: PackedStringArray = []
	if r.has("res"):
		parts.append(main.economy.amounts_text(r.res))
	for id in r.get("unlock", []):
		parts.append(str(main.catalog.get_type(str(id)).get("name", id)))
	if r.has("tech"):
		parts.append("free tech")
	return ("+" + ", ".join(parts)) if not parts.is_empty() else ""


func _reward(q: Dictionary) -> void:
	var r: Dictionary = q.get("reward", {})
	for res in r.get("res", {}):
		main.economy.resources.add(str(res), float(r.res[res]))
	for id in r.get("unlock", []):
		village.shop.unlock(main.town, str(id), bool(r.get("realm", false)))
	var tech := ""
	if str(r.get("tech", "")) == "cheapest":
		tech = cheapest_tech()
		if tech != "":
			main.research.complete(tech)
	var extra := reward_text(q)
	if tech != "":
		extra = "+" + str(main.research.tech(tech).get("name", tech))
	main.show_message("Quest done: %s! %s" % [q.get("title", q.id), extra], main.NEWS_SECONDS)


## Id of the cheapest tech not done whose needs are done ("" if none).
func cheapest_tech() -> String:
	var best := ""
	var best_c := INF
	for t in main.research.techs:
		var id := str(t.id)
		if main.research.is_done(id) or not main.research.missing_needs(id).is_empty():
			continue
		var c := 0.0
		for k in t.get("cost", {}):
			c += float(t.cost[k])
		if c < best_c:
			best_c = c
			best = id
	return best


func save_state() -> Dictionary:
	return {"index": index, "trained": trained}


func load_state(s: Dictionary) -> void:
	index = clampi(int(s.get("index", 0)), 0, chain.size())
	trained = int(s.get("trained", 0))
	check(true)
