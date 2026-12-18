class_name SaveGame
extends RefCounted
## Save files: read, write and check them. What goes INTO a save is collected
## by main.gd (collect_state / apply_save) and the systems it asks.
##
## Files (user:// = %APPDATA%\Godot\app_userdata\Corner Kingdoms on Windows,
## the browser's IndexedDB in the web build, kept across reloads):
##   user://savegame.json   Save game button in the pause menu
##   user://autosave.json   every AUTOSAVE_SECONDS of unpaused play (once the
##                          Keep exists)
## Tests never touch those: when a test has redirected SettingsStore's file
## (they all do), saves go to user://test_savegame.json / test_autosave.json.
##
## Format: JSON {"game": GAME, "version": VERSION, "saved_at": "...",
## "play_time": seconds, "state": ...}. `state` is written with
## JSON.from_native (ints, floats, Vector2/Vector2i and typed arrays come back
## exactly) and read with JSON.to_native with objects NOT allowed, so a save
## file can never run code.
## Version history: 1 = first version. 2 (raids + biomes chat) adds "map",
## "building_hp", "raids", "objects" and "research". A file with a higher
## version is refused ("newer version"); older versions are upgraded step by
## step in _upgrade() (1 -> 2: Meadow, full HP, no raid, no research).
## 3 (settlements chat) adds "settlements" (one entry per Settlement, the same
## per-city keys as the home town at the top level, without stock/research),
## "view_town" (city on screen) and "unlocked" (2 -> 3: none).
## 4 (villages chat, village mode) adds "quests" ({index, trained}) at the top
## and, per city (home at the top, every Settlement entry), "shop" (unlocked
## building ids) and "camps" (neutral camps; their guards are army units).
## 3 -> 4: no quest progress (the chain catches up quietly from the game),
## shop unlocks latched from the buildings, fresh camps that avoid the
## buildings already there. All three are optional (a game without village
## mode, e.g. in old tests, writes none of them).
## 5 adds optional training counts, queued waypoints and faction/camp state.
## 6 (villager jobs chat, village mode) adds, per city (home at the top, every
## Settlement entry), "jobs" ({pool, assigned: {job: n}, arrive, overcrowd,
## starve, founded}), "impress" ({bonus, grace, level}) and "desires"
## ({mood: {group: 0..100}, raid_left}). All three are optional: a file
## without "jobs" (version 5 and older, or a game without village mode) loads
## with as many villagers as the old fixed workers, every slot filled, bonus 0
## and every mood 100, which plays exactly like the old economy.
## 7 (4x4 Storehouse chat) changes what the building type "storehouse" means in
## village mode: 4x4, +200 storage. A save is only {id, type, origin} per
## building, so older saves are marked ("storehouse_upgrade": true, on the home
## town and on every Settlement entry) and village mode then replaces each old
## 1x1 Storehouse on load (storehouse_upgrade.gd): a free 4x4 near it, else the
## legacy type "small_storehouse". A version 7 file is never touched.
## 8 (growing map chat) adds "growth" ({level, steps: [{bounds, water, rock,
## objects, caves}]}, map_growth.gd), written only once the home map grew:
## each step's land as it was made, replayed on load before the buildings go
## back. Tiles may be negative (land added on the left / top). Settlements are
## gone: an older file's "settlements", "view_town" and "unlocked" are read but
## ignored (the home city loads whole); version 8 files have none of them.
## 10 (real carrying) adds optional "carry" ({buffers: {producer id: amount},
## carriers: [{src, depot, path, idx, pos, back, wait, idle, halt, load,
## walked, variant}]}, carriers.gd save_state): what waits in each producer's
## buffer and the carriers on their way. 9 -> 10: nothing to convert, a file
## without it starts with empty buffers and a fresh carrier at every producer.
## 12 (soldier levels) adds "rank" and "xp" to every player army unit. An older
## load needs nothing on the state: army.load_state fills both in (Recruit,
## 0 XP), so older soldiers start at the bottom rank.

const GAME := "Corner Kingdoms"
const MapGrowthScript := preload("res://scripts/map_growth.gd")
## Version 5 adds optional training counts, queued waypoints, hostile faction
## progression and overrun state for neutral camps. Version 6 adds the villager
## pool, impressiveness and desires of each city (village mode). Version 7: the
## Storehouse is 4x4 in village mode (see _upgrade). Version 8: map growth.
## Version 9: the trees. Version 10: real carrying ("carry", see above).
## Version 11: tree stages (sapling/young/grown), growth progress and each
## Woodcutter's planting timer ("tree_plant"); an old "stump" loads as a
## sapling at progress 0 (trees.gd load_state). Version 12: soldier rank and XP.
## Version 13: armies (the flags, "flags": {flags, next}); each soldier's own
## "army" field says which flag holds it. A version 12 save has no "flags" and
## no unit "army" field, so every soldier loads free. Version 14: each flag also
## carries "pending" (men still training for it); a version 13 flag has none and
## loads with pending 0. Version 15: construction (stage C1) adds the optional
## "construction" key, the building sites in progress: [{target, origin, size,
## done, need, paid}] (scripts/construction.gd). A site is NOT in "buildings":
## apply_save puts it back from that list, with a new building id, so a load
## keeps its progress. A version 14 save has no "construction" and loads with
## every building complete. Version 16 (stage C2): a site says what it costs and
## what has been DELIVERED ("cost", "delivered" in place of "paid": a version 15
## site was paid in full, so it loads fully delivered), and the optional
## "builder" key holds a load in the builder's hands: {site: [x, y], res, load}
## (builders.gd). No "builder" = the builder starts its trip again.
## Stage D1 adds the optional top-level "day_time" (seconds into the day/night
## cycle) with no version bump: a save without it starts at the beginning of the day.
## Version 17 (ALIVE stage 2, the builder crew): the optional "builders_wanted"
## (the player's builder count, 0..builders_max; missing = the data's
## "builders", 1) and "builder_crew" (the loads in the other builders' hands, one
## {site, res, load} or {} per builder after the first; "builder" stays the
## first builder's). A version 16 save loads with one builder, as it was.
## Version 18 (ALIVE stage 7, the wolf): the wolf is a unit in "army" ("wolf":
## true, with its task, timers and load as plain fields), and the optional
## "wolf" key holds {respawn, dig, kills, deaths, delivered} (wolf.gd). A version
## 17 save has no Wolf Den, so it loads with no wolf and the full dig wait.
## Version 19 (the wolf's jobs and forms, WOLF_CREATURE_PLAN.md section 10): the
## "wolf" key adds job, spirit, form, form_at, the power timers, steal, watered
## Farms, hunt_camp, falling_back and tallies (wolf.gd save_state); the wolf unit
## may carry "look" / "dmg_mult" / "site" fields. A version 18 save loads a Grey
## Elder, spirit 0, on Free, with no timers.
## Version 21 (the wolf's levels, Jamie 2026-12-14): the "wolf" key adds "xp" and
## "level"; a version 20 save loads with level 1 and 0 XP (its old body).
## Version 20 (wolf orders, Jamie 2026-12-14): the "wolf" key adds "order" (a click
## steered the wolf: gather / attack / wreck / build / move, wolf.gd). A version 19
## save loads with no order.
## Version 22 (Dusk A-weather, scripts/weather.gd): the optional top-level
## "game_time" (seconds of game time since the game began, the weather clock:
## it follows the game speed and stops while paused, unlike play_time). The
## weather schedule is a pure function of the map id and that clock, so nothing
## else is saved. A version 21 save loads with game_time = play_time.
## Version 23 (Dusk C-ruins, scripts/ruins.gd): the optional top-level
## "ruin_seed" (the int the 2 ruins' positions are hashed from) and
## "ruin_guards" ([guards left per ruin]). A version 22 save gets
## ruin_seed = hash(map_id) and full guards ([3, 3]) in _upgrade, so it loads
## with the same two ruins a new game at that seed would roll.
const VERSION := 23
const AUTOSAVE_SECONDS := 120.0
const MANUAL := "manual"
const AUTO := "auto"

## Set just before the scene reloads for a Load: {"state", "label", "scale"}.
## The new Main applies it at the end of _ready().
static var pending: Dictionary = {}
## Test hook: the next swap-in rename fails (as if the file were locked).
static var fail_next_rename := false


## File for slot MANUAL or AUTO.
static func path_for(slot: String) -> String:
	var test := SettingsStore.default_path != "user://settings.cfg"
	var base := "autosave" if slot == AUTO else "savegame"
	return "user://%s%s.json" % ["test_" if test else "", base]


## True if slot has a save (or only its ".bak", left by a crash mid-swap).
static func exists(slot: String) -> bool:
	return FileAccess.file_exists(path_for(slot)) or FileAccess.file_exists(path_for(slot) + ".bak")


## Writes `state` to `path`. Returns "" on success, else a short reason.
static func write(path: String, state: Dictionary, play_time := 0.0) -> String:
	var doc := {
		"game": GAME, "version": VERSION,
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"play_time": play_time,
		"state": JSON.from_native(state),
	}
	var text := JSON.stringify(doc, "", true, true)   # full float precision
	# Write to a temp file first, then swap it in, so a crash mid-write never
	# leaves a half-written save behind.
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return "Save failed (%s)" % error_string(FileAccess.get_open_error())
	f.store_string(text)
	f.close()
	var dir := DirAccess.open(path.get_base_dir())
	if dir == null:
		return "Save failed (no folder)"
	# Swap: old save -> <save>.bak, temp -> <save>, then drop the .bak. If the
	# temp can't be renamed in, the old save is put back, so a failed save
	# never leaves the player with no save at all.
	var name := path.get_file()
	var bak := name + ".bak"
	var had_old := dir.file_exists(name)
	if had_old:
		if dir.file_exists(bak):
			dir.remove(bak)
		var e := dir.rename(name, bak)
		if e != OK:
			dir.remove(tmp.get_file())
			return "Save failed (%s)" % error_string(e)
	var err := ERR_FILE_CANT_WRITE if fail_next_rename else dir.rename(tmp.get_file(), name)
	fail_next_rename = false
	if err != OK:
		if had_old:
			dir.rename(bak, name)
		dir.remove(tmp.get_file())
		return "Save failed (%s)" % error_string(err)
	if had_old:
		dir.remove(bak)
	return ""


## Reads and checks a save. Returns {"ok": true, "state", "saved_at",
## "play_time", "version"} or {"ok": false, "error": "short reason"}.
static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path) and FileAccess.file_exists(path + ".bak"):
		path += ".bak"   # a crash between the two renames of write()
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "No save yet"}
	var text := FileAccess.get_file_as_string(path)
	var json := JSON.new()
	if text.strip_edges() == "" or json.parse(text) != OK or not json.data is Dictionary:
		return {"ok": false, "error": "Save file is broken"}
	var doc: Dictionary = json.data
	if str(doc.get("game", "")) != GAME:
		return {"ok": false, "error": "Not a Corner Kingdoms save"}
	var v = doc.get("version", null)
	if not (v is float or v is int):
		return {"ok": false, "error": "Save file is broken"}
	if int(v) > VERSION:
		return {"ok": false, "error": "Save is from a newer version"}
	if int(v) < 1:
		return {"ok": false, "error": "Save file is broken"}
	var state = JSON.to_native(doc.get("state", null), false)
	if not state is Dictionary:
		return {"ok": false, "error": "Save file is broken"}
	state = _upgrade(state, int(v))
	var why := check_state(state)
	if why != "":
		return {"ok": false, "error": why}
	return {"ok": true, "state": state, "version": int(v),
		"saved_at": str(doc.get("saved_at", "")), "play_time": float(doc.get("play_time", 0.0))}


## Old save -> current layout, one version at a time.
static func _upgrade(state: Dictionary, from_version: int) -> Dictionary:
	if from_version < 2:
		# Version 1 knew one map (Meadow), no building HP (all full), no raids,
		# no map objects and no research.
		state["map"] = "meadow"
		state["building_hp"] = {}
		state["raids"] = {}
		state["objects"] = []
		state["research"] = {}
	if from_version < 4:
		# Version 3 had no village mode: empty quest progress; "shop" and
		# "camps" stay missing, which the game reads as "work them out".
		state["quests"] = {}
	if from_version < 5:
		# Per-town systems fill their new fields with safe defaults on load.
		pass
	if from_version < 6:
		# No "jobs" / "impress" / "desires": village.after_load gives every city
		# the old fixed workers as villagers, no bonus and content moods.
		pass
	if from_version < 7:
		# 1x1 Storehouses: replaced when the buildings are placed (village mode only).
		state["storehouse_upgrade"] = true
	# Version 10: no "carry" = empty buffers, carriers start at their producers.
	if from_version < 12:
		# Soldier rank and XP live on the army units; army.load_state gives an
		# old soldier rank 0 and 0 XP (nothing to change on the state).
		pass
	# Version 8: no "growth" = the map as it was (level 0). Settlements (3-7)
	# stay in the state but nothing loads them.
	# Version 11: the tree stages. A version 9 or 10 "stump" is read as a sapling at
	# growth 0 and "standing" as grown (trees.gd load_state), so nothing needs
	# re-shaping here; "tree_plant" is simply missing and starts at zero.
	if from_version < 22:
		# Dusk A-weather: a version 21 (and older) save has no game-time clock;
		# it gets game_time = play_time.
		var pt = state.get("play_time", 0.0)
		state["game_time"] = float(pt) if _num(pt) else 0.0
	if from_version < 23:
		# Dusk C-ruins: a version 22 save has no ruin seed or guard counts. It
		# gets the fixed seed hash(map_id) and full guards for its 2 ruins.
		state["ruin_seed"] = hash(str(state.get("map", "")))
		state["ruin_guards"] = [3, 3]
	return state


## "" if `state` has everything apply_save needs, else why not. Checks the
## shape only (keys and types, one level into the lists apply_save() walks),
## so a hand-edited or cut-off file is refused before the scene reloads.
static func check_state(state: Dictionary) -> String:
	var need := {"stock": TYPE_DICTIONARY, "research": TYPE_DICTIONARY}
	for k in need:
		if not state.has(k) or typeof(state[k]) != need[k]:
			return "Save file is broken"
	var why := _town_check(state)
	if why != "":
		return why
	if not (_stock_ok(state.stock) and _research_ok(state.research)):
		return "Save file is broken"
	var qs = state.get("quests", {})
	if not (qs is Dictionary and _num(qs.get("index", 0)) and _num(qs.get("trained", 0))):
		return "Save file is broken"
	if state.has("growth") and not MapGrowthScript.check(state.growth):
		return "Save file is broken"
	if state.has("trees") and not _trees_ok(state.trees):
		return "Save file is broken"
	if state.has("tree_plant") and not _plant_ok(state.tree_plant):
		return "Save file is broken"
	if state.has("construction") and not _construction_ok(state.construction):
		return "Save file is broken"
	if state.has("builder") and not _builder_ok(state.builder):
		return "Save file is broken"
	if state.has("builders_wanted") and not _num(state.builders_wanted):
		return "Save file is broken"
	if state.has("builder_crew") and not (state.builder_crew is Array
			and (state.builder_crew as Array).all(func(d): return _builder_ok(d))):
		return "Save file is broken"
	# Day and night (stage D1): the time of day is optional and does NOT change
	# the version. A number of seconds into the cycle; a save without it starts
	# at the beginning of the day.
	if state.has("day_time") and not _num(state.day_time):
		return "Save file is broken"
	# Dusk A-weather (version 22): the game-time clock, optional (a save without
	# it starts at 0); the schedule is not saved.
	if state.has("game_time") and not _num(state.game_time):
		return "Save file is broken"
	# Dusk C-ruins (version 23): the ruins' seed and per-ruin guard counts,
	# optional (a save without them keeps the seed from a v22 upgrade).
	if state.has("ruin_seed") and not _num(state.ruin_seed):
		return "Save file is broken"
	if state.has("ruin_guards") and not _ruin_guards_ok(state.ruin_guards):
		return "Save file is broken"
	return ""


## The keys of the city (at the top level of the state).
static func _town_check(state: Dictionary) -> String:
	var need := {"buildings": TYPE_ARRAY, "next_building": TYPE_INT,
		"reserved": TYPE_INT, "queues": TYPE_DICTIONARY, "army": TYPE_DICTIONARY,
		"caves": TYPE_ARRAY, "dungeons": TYPE_DICTIONARY, "camera": TYPE_VECTOR2I,
		"map": TYPE_STRING, "building_hp": TYPE_DICTIONARY, "raids": TYPE_DICTIONARY,
		"objects": TYPE_ARRAY}
	for k in need:
		if not state.has(k) or typeof(state[k]) != need[k]:
			return "Save file is broken"
	if not MapCatalog.exists(state.map):
		return MapCatalog.missing_reason(state.map)
	for b in state.buildings:
		if not (b is Dictionary and b.get("type") is String and b.get("origin") is Vector2i and b.get("id") is int):
			return "Save file is broken"
	if not _army_ok(state.army):
		return "Save file is broken"
	for d in state.dungeons.get("worlds", {}).values():
		if not (d is Dictionary and d.get("army") is Dictionary and _army_ok(d.army)):
			return "Save file is broken"
	if not (_queues_ok(state.queues) and _building_hp_ok(state.building_hp)
			and _raids_ok(state.raids) and _all_numbers(state.objects)):
		return "Save file is broken"
	if not (_shop_ok(state.get("shop", [])) and _camps_ok(state.get("camps", []))):
		return "Save file is broken"
	if not (_jobs_ok(state.get("jobs", {})) and _impress_ok(state.get("impress", {}))
			and _desires_ok(state.get("desires", {})) and _carry_ok(state.get("carry", {}))):
		return "Save file is broken"
	return ""


## Village mode (version 6): {pool, assigned: {job: n}, arrive, overcrowd, starve, founded, auto (the Always switch)}
static func _jobs_ok(j) -> bool:
	if not (j is Dictionary and _num(j.get("pool", 0)) and _num(j.get("arrive", 0)) and _num(j.get("overcrowd", 0))
			and _num(j.get("starve", 0)) and j.get("founded", true) is bool and j.get("auto", false) is bool
			and j.get("assigned", {}) is Dictionary):
		return false
	return j.get("assigned", {}).values().all(func(v): return _num(v))


## Village mode (version 6): {bonus, grace, level}
static func _impress_ok(i) -> bool:
	return i is Dictionary and _num(i.get("bonus", 0)) and _num(i.get("grace", 0)) and _num(i.get("level", 0))


## Village mode (version 6): {mood: {group: number}, raid_left}
static func _desires_ok(d) -> bool:
	return d is Dictionary and d.get("mood", {}) is Dictionary and d.get("mood", {}).values().all(func(v): return _num(v)) \
		and _num(d.get("raid_left", 0))


## Village mode (version 10): {buffers: {id: amount}, carriers: [{src, depot, path, idx, pos, back, wait, idle, halt, load, walked, variant}]}
static func _carry_ok(c) -> bool:
	if not (c is Dictionary and c.get("buffers", {}) is Dictionary and c.get("carriers", []) is Array):
		return false
	var buf: Dictionary = c.get("buffers", {})
	if not (buf.keys().all(func(k): return k is int) and buf.values().all(func(v): return _num(v))):
		return false
	for s in c.get("carriers", []):
		if not (s is Dictionary and s.get("src") is int and s.get("depot") is int and s.get("idx") is int
				and s.get("path") is Array and s.get("pos") is Vector2 and s.get("variant") is int
				and _num(s.get("wait")) and _num(s.get("load")) and _num(s.get("walked"))
				and s.get("back") is bool and s.get("idle") is bool and s.get("halt") is bool):
			return false
		if not s.path.all(func(p): return p is Vector2i):
			return false
	return true


## Village mode (version 4): ["market", ...]
static func _shop_ok(s) -> bool:
	return s is Array and s.all(func(v): return v is String)


## Village mode (version 4): [{id, name, origin, center, hostile, won, calm, paid}]
static func _camps_ok(list) -> bool:
	if not list is Array:
		return false
	for c in list:
		if not (c is Dictionary and c.get("id") is String and c.get("origin") is Vector2i
				and c.get("center") is Vector2 and c.get("won") is bool and c.get("paid", {}) is Dictionary):
			return false
		if c.has("lost") and not c.lost is bool:
			return false
	return true


## Village mode (version 9): [{tile: [x, y], state, grow, hits}]. Version 10
## adds the "sapling" / "young" / "grown" states with their growth progress.
static func _trees_ok(list) -> bool:
	if not list is Array:
		return false
	for t in list:
		if not (t is Dictionary and t.get("tile") is Array and t.get("tile").size() == 2
				and _num(t.get("tile")[0]) and _num(t.get("tile")[1]) and t.get("state") is String):
			return false
		if t.has("regrow") and not _num(t.get("regrow")):
			return false
		if t.has("grow") and not _num(t.get("grow")):
			return false
	return true


## Version 10: {"<building id>": {t: seconds, n: count, r: seconds}}.
static func _plant_ok(d) -> bool:
	if not d is Dictionary:
		return false
	for k in d:
		var e = d[k]
		if not e is Dictionary:
			return false
		for key in ["t", "n", "r"]:
			if e.has(key) and not _num(e[key]):
				return false
	return true


## Version 15: [{"target", "origin", "size", "done", "need", "paid"}], one per
## building site in progress (scripts/construction.gd). Version 16 replaces
## "paid" with "cost" + "delivered" (a version 15 site loads fully delivered).
static func _construction_ok(list) -> bool:
	if not list is Array:
		return false
	for e in list:
		if not (e is Dictionary and e.get("target") is String and e.get("origin") is Vector2i
				and e.get("size") is Vector2i and _num(e.get("done")) and _num(e.get("need"))):
			return false
		var cost = e.get("cost", e.get("paid", {}))
		if not (cost is Dictionary and cost.values().all(func(v): return _num(v))):
			return false
		if e.has("delivered"):
			if not (e.delivered is Dictionary and e.delivered.values().all(func(v): return _num(v))):
				return false
		if e.has("hp") and not _num(e.hp):
			return false
	return true


## Version 16: the builder's own state: {} (nothing in its hands) or
## {"site": [x, y], "res": "wood", "load": 10} (builders.gd).
static func _builder_ok(d) -> bool:
	if not d is Dictionary:
		return false
	if d.is_empty():
		return true
	var at = d.get("site", null)
	return at is Array and at.size() == 2 and _num(at[0]) and _num(at[1]) \
		and d.get("res") is String and _num(d.get("load"))


## Version 23 (Dusk C-ruins): [guards left per ruin, 0..3].
static func _ruin_guards_ok(list) -> bool:
	return list is Array and list.all(func(v): return _num(v) and float(v) >= 0.0)


## Checks one level deeper than the keys above: every value apply_save() reads
## with a fixed type. Keys may be missing where the game has a default (a
## version 1 file upgrades to empty raids / research).
static func _num(v) -> bool:
	return v is int or v is float


static func _all_numbers(list: Array) -> bool:
	return list.all(func(v): return _num(v))


static func _stock_ok(stock: Dictionary) -> bool:
	return stock.values().all(func(v): return _num(v))


## {barracks id: [{"party": String, "left": seconds}]}
static func _queues_ok(q: Dictionary) -> bool:
	for id in q:
		if not (_num(id) or str(id).is_valid_int()) or not q[id] is Array:
			return false
		for e in q[id]:
			if not (e is Dictionary and e.get("party") is String and _num(e.get("left"))
					and _num(e.get("count", 3)) and e.get("cost", {}) is Dictionary):
				return false
	return true


## {building id: [hp, seconds since hit, regen timer (optional)]}
static func _building_hp_ok(d: Dictionary) -> bool:
	for id in d:
		var v = d[id]
		if not (_num(id) or str(id).is_valid_int()) or not v is Array or v.size() < 2 or not _all_numbers(v):
			return false
	return true


## {"pending": [{cave, left, level, kinds, name, noun}], "defs": {kind: def}, "started"}
static func _raids_ok(r: Dictionary) -> bool:
	if not (r.get("pending", []) is Array and r.get("defs", {}) is Dictionary and _num(r.get("started", 0))):
		return false
	if r.has("faction"):
		var faction = r.faction
		if not (faction is Dictionary and faction.get("id", "") is String and faction.get("name", "") is String
				and faction.get("source_tile", Vector2i.ZERO) is Vector2i and _num(faction.get("elapsed", 0.0))
				and _num(faction.get("next_in", 0.0)) and _num(faction.get("stage", 0))
				and _num(faction.get("sent", 0))):
			return false
	for p in r.get("pending", []):
		if not (p is Dictionary and p.get("cave") is String and _num(p.get("left")) and _num(p.get("level"))
				and p.get("kinds") is Array and str(p.get("name", "")) != ""):
			return false
	return r.get("defs", {}).values().all(func(v): return v is Dictionary)


## {"done": [tech ids], "current": tech id or "", "left": seconds}
static func _research_ok(r: Dictionary) -> bool:
	return r.get("done", []) is Array and r.get("current", "") is String and _num(r.get("left", 0.0))


static func _army_ok(a: Dictionary) -> bool:
	if not (a.get("units") is Array and a.get("projectiles") is Array):
		return false
	if not a.projectiles.all(func(p): return p is Dictionary):
		return false
	for u in a.units:
		if not (u is Dictionary and u.get("uid") is int and u.get("hp") is int and u.get("max_hp") is int
				and u.get("pos") is Vector2 and u.get("goal") is Vector2i and u.get("kind") is String
				and u.get("side") is String and u.get("path") is Array):
			return false
		if u.has("waypoints") and not (u.waypoints is Array and u.waypoints.all(func(w):
			return w is Dictionary and w.get("tile") is Vector2i and w.get("elevated", false) is bool)):
			return false
	return true
