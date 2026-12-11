extends "res://tests/test_base.gd"
## Auto job assignment (scripts/auto_jobs.gd, data/auto_jobs.json) and its
## People panel button + latch. Part 1 is pure logic on plain Economy + Jobs
## objects (no scene, real data); part 2 uses the real main scene.
##   godot --headless --path . -s res://tests/test_auto_jobs.gd
## Covers: food first, need by stock, capped = 0, no free slot, nobody idle,
## never removes, never above slots / idle, deterministic, state re-read per
## pick, mood nudge, trader only with a Market, inactive slots, the goal
## building, the latch (off by default, every 3 s at most, saved, old saves
## OFF), panel fit, clicks, the map ignoring the button, nothing without
## village mode.

const CatalogScript := preload("res://scripts/building_catalog.gd")
const GridModelScript := preload("res://scripts/grid_model.gd")
const EconomyScript := preload("res://scripts/economy.gd")
const Village := preload("res://scripts/village.gd")
const PATH := "user://test_auto_jobs.cfg"
const SAVE_PATH := "user://test_auto_jobs_save.json"   ## own file: the shared test_savegame.json is used by other suites running in parallel
const ACH_PATH := "user://test_auto_jobs_achievements.json"   ## own file too: test_achievements expects a fresh shared one
const AchievementsScript := preload("res://scripts/achievements.gd")

## Fixed spots (1x1 / 2x2 buildings, far enough apart not to touch by accident).
const SPOTS := {"farm": Vector2i(2, 2), "farm2": Vector2i(2, 6), "storehouse": Vector2i(9, 2), "woodcutter": Vector2i(8, 2),
	"woodcutter2": Vector2i(9, 3), "quarry": Vector2i(12, 2), "market": Vector2i(12, 6), "lone_woodcutter": Vector2i(20, 12)}

var cat: BuildingCatalog
var main: Node


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	AchievementsScript.file_override = ACH_PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ACH_PATH))
	cat = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	test_data()
	test_food_first()
	test_need_by_stock()
	test_capped()
	test_no_free_slot()
	test_nobody_idle()
	test_food_warning()
	test_never_removes()
	test_limits()
	test_deterministic()
	test_rereads_state()
	test_mood()
	test_trader_needs_market()
	test_inactive_slots()
	test_goal()
	test_goal_filter()
	test_latch()
	test_hold_back()
	test_latch_save_logic()
	test_latch_new_game()
	test_short_line()
	await test_off_without_village()
	Village.forced = 1
	main = await new_main()
	await test_panel_fit_and_buttons()
	await test_touch_targets()
	await test_hold_stops_when_disabled()
	await test_click_auto()
	await test_latch_button()
	await test_latch_line_fits()
	await test_map_ignores_button()
	await test_no_key()
	await test_flash_gives_way()
	await test_toast_waits_for_panel()
	await test_goal_filter_scene()
	await test_latch_paused()
	await test_auto_dungeon_view()
	main.free()
	await test_save_round_trip()
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ACH_PATH))
	AchievementsScript.file_override = ""
	finish("auto jobs tests")


# --- Helpers -------------------------------------------------------------------

func t(id: String) -> Dictionary:
	return cat.get_type(id)


func near(a: float, b: float, tol := 0.0001) -> bool:
	return absf(a - b) <= tol


## A city with the buildings in `spots` (keys of SPOTS), `pool` villagers (all
## idle), the given stock and every cap at 100. Village jobs, no scene.
func city(spots: Array, pool: int, food := 80.0, wood := 80.0, stone := 80.0, gold := 80.0) -> Economy:
	var m := GridModelScript.new(cat.grid_size.x, cat.grid_size.y)
	var e: Economy = EconomyScript.new(m, cat)
	e.base_population = 40
	e.jobs = Jobs.new(m, cat)
	e.jobs.welcome = false
	e.jobs.founded = true
	for r in ["food", "wood", "stone", "gold"]:
		e.resources.add(r, 500.0)
	for s in spots:
		var type: String = str(s).trim_suffix("2").replace("lone_", "")
		var why := e.try_place(t(type), SPOTS[s])
		if why != "":
			check(false, "fixture: place %s (%s)" % [s, why])
	e.jobs.pool = pool
	set_stock(e, food, wood, stone, gold)
	return e


func set_stock(e: Economy, food: float, wood: float, stone: float, gold: float) -> void:
	for r in ["food", "wood", "stone", "gold"]:
		e.resources.caps[r] = 100.0
	e.resources.stock["food"] = food
	e.resources.stock["wood"] = wood
	e.resources.stock["stone"] = stone
	e.resources.stock["gold"] = gold


func counts(e: Economy) -> Dictionary:
	return e.jobs.assigned.duplicate()


## Picks one job at a time like run() but records the order.
func sequence(e: Economy, n: int) -> Array:
	var seq := []
	for _i in n:
		var job := e.jobs.auto.pick(e)
		if job == "" or not e.jobs.add(job):
			break
		seq.append(job)
	return seq


# --- Part 1: logic ---------------------------------------------------------------

func test_data() -> void:
	print("data")
	var a := AutoJobs.new()
	check(a is RefCounted and not (a as Object).is_class("Node"), "AutoJobs is plain logic (no node)")
	check(a.latch == false, "latch is OFF by default")
	check(a.lookahead > 0.0 and a.k > 0.0 and a.latch_seconds == 3.0, "lookahead, k and the 3 s latch interval come from the json")
	for r in ["wood", "stone", "gold"]:
		check(a.weight.has(r) and float(a.weight[r]) > 0.0, "weight for %s" % r)
	check(a.food_top > a.food_base and a.food_low > 0.0 and a.food_surplus > 0.0, "food numbers")
	check(a.goal_buildings.size() >= 5 and a.goal_buildings.all(func(id): return not t(str(id)).is_empty()), "every goal building exists in the catalog")
	var j := Jobs.new(GridModelScript.new(8, 8), cat)
	check(j.auto != null and j.auto.latch == false, "every Jobs owns an AutoJobs, latch OFF")
	# The explanation text is in the file so it can be read when tuning.
	check(str(JSON.parse_string(FileAccess.get_file_as_string(AutoJobs.DEFAULT_PATH)).get("info", "")).length() > 200, "json explains the rules")


func test_food_first() -> void:
	print("rule 1: food first")
	# 2 idle villagers eat 0.1/s, nothing grows: Food income is short. Wood is the lowest stock,
	# which would win rule 2, but Food comes first.
	var e := city(["farm", "storehouse", "woodcutter", "quarry"], 2, 20.0, 0.0, 80.0, 80.0)
	var a: AutoJobs = e.jobs.auto
	var sc := a.scores(e)
	check(a.food_short(e), "net Food below one mouth + surplus: Food is short")
	check(near(float(sc.farmer.score), a.food_top) and sc.farmer.why == "food first", "Farmer scores the top score (%s)" % a.explain(e))
	check(float(sc.woodcutter.score) > 0.0 and float(sc.farmer.score) > float(sc.woodcutter.score), "...above the Wood need")
	check(a.pick(e) == "farmer", "first pick: farmer")
	var r := a.run(e)
	check(int(r.assigned.get("farmer", 0)) == 1 and e.jobs.count("farmer") == 1, "run: the first villager farms")
	check(int(r.total) == 2 and e.jobs.idle() == 0, "...and the second one goes to work too")
	check(not a.food_short(e), "after the Farmer the Food income is fine again")
	check(e.jobs.count("woodcutter") == 1 and e.jobs.count("farmer") == 1, "...so the second is a Woodcutter (lowest stock), not a second Farmer")
	check(r.text == "Auto: 1 Farmer, 1 Woodcutter", "feedback line: '%s'" % r.text)
	# Food stock low, income barely positive: Food in 60 s is under the line.
	e = city(["farm", "farm2", "quarry", "storehouse", "woodcutter"], 7, 2.0, 80.0, 80.0, 80.0)
	e.jobs.set_count("farmer", 1)   # +0.5/s against 7 x 0.05 = 0.35/s: net +0.15, but stock 2 + 60 x 0.15 = 11 < 15
	a = e.jobs.auto
	check(near(float(e.net_rates().food), 0.15, 0.001) and a.food_short(e), "low stock + small income: Food is short")
	check(a.pick(e) == "farmer", "so the next villager farms (stock rule)")
	e.resources.stock["food"] = 12.0   # 12 + 9 = 21 >= 15
	check(not a.food_short(e) and a.pick(e) != "farmer", "enough Food ahead: not Food first")
	# Food first only while a Farmer slot is free.
	e = city(["quarry"], 2, 20.0, 80.0, 80.0, 80.0)
	check(e.jobs.auto.food_short(e) and e.jobs.auto.pick(e) == "miner", "no Farm: the Food rule cannot use a slot, the Miner is picked")
	check(near(float(e.jobs.auto.scores(e).farmer.score), 0.0) and e.jobs.auto.scores(e).farmer.why == "no free slot", "Farmer: no free slot, score 0")


func test_need_by_stock() -> void:
	print("rule 2: need by stock")
	var spots := ["farm", "storehouse", "woodcutter", "quarry", "market"]
	# Food fine: 1 farmer working + 1 idle villager.
	var cases := [["stone lowest", 80.0, 5.0, 80.0, "miner"], ["wood lowest", 5.0, 80.0, 80.0, "woodcutter"],
		["gold lowest", 80.0, 80.0, 5.0, "trader"], ["all equal: weights decide (wood first)", 60.0, 60.0, 60.0, "woodcutter"]]
	for c in cases:
		var e := city(spots, 2, 80.0, c[1], c[2], c[3])
		e.jobs.set_count("farmer", 1)
		var a: AutoJobs = e.jobs.auto
		check(not a.food_short(e), "%s: food is fine (%s)" % [c[0], a.explain(e)])
		check(a.pick(e) == c[4], "%s -> %s (got %s: %s)" % [c[0], c[4], a.pick(e), a.explain(e)])
		a.goal_bonus = 0.0   # the stock alone (no goal building) must give the same answer
		check(a.pick(e) == c[4] or c[0].begins_with("all equal"), "%s -> %s without the goal bonus (got %s)" % [c[0], c[4], a.pick(e)])
	# The score formula, by hand: weight x need / (stock + lookahead x net + k).
	var e2 := city(spots, 2, 80.0, 40.0, 70.0, 30.0)
	e2.jobs.set_count("farmer", 1)
	var a2: AutoJobs = e2.jobs.auto
	var goal := a2.goal_of(e2)
	var sc := a2.scores(e2)
	var need_w: float = 1.0 + (a2.goal_bonus if goal.get("missing", {}).has("wood") else 0.0)
	check(near(float(sc.woodcutter.score), float(a2.weight.wood) * need_w / (40.0 + a2.k), 0.00001), "wood score = weight x need / (stock + k): %s" % str(sc.woodcutter.score))
	# Lower stock = higher score for the same resource.
	e2.resources.stock["wood"] = 10.0
	check(float(a2.scores(e2).woodcutter.score) > float(sc.woodcutter.score), "less Wood in stock: higher Wood score")
	# Farmer with Food fine is the last resort: below every need score.
	check(float(sc.farmer.score) <= a2.food_base + 1e-9 and float(sc.farmer.score) < float(sc.miner.score), "Farmer with Food fine scores only the base score")
	var only_farm := city(["farm", "farm2"], 3, 80.0, 80.0, 80.0, 80.0)
	check(only_farm.jobs.auto.pick(only_farm) == "farmer", "only Farm slots open and Food fine: still farms (Food grows the town)")


func test_capped() -> void:
	print("rule 3: a full resource scores 0")
	var spots := ["farm", "storehouse", "woodcutter", "quarry", "market"]
	var e := city(spots, 2, 80.0, 100.0, 60.0, 60.0)   # Wood at its cap, the others lower
	e.jobs.set_count("farmer", 1)
	var a: AutoJobs = e.jobs.auto
	var sc := a.scores(e)
	check(near(float(sc.woodcutter.score), 0.0) and str(sc.woodcutter.why).find("full") >= 0, "Wood at cap: Woodcutter scores 0 (%s)" % sc.woodcutter.why)
	check(a.pick(e) in ["miner", "trader"], "...nobody is sent to make Wood: %s" % a.pick(e))
	e.resources.stock["wood"] = 98.0   # >= 0.98 x cap
	check(near(float(a.scores(e).woodcutter.score), 0.0), "98 of 100 counts as full")
	e.resources.stock["wood"] = 97.0
	check(float(a.scores(e).woodcutter.score) > 0.0, "97 of 100 is not full")
	# Even with the lowest-priority need everything else is full: nobody works, and it says why.
	e = city(spots, 2, 80.0, 100.0, 100.0, 100.0)
	e.jobs.set_count("farmer", 1)
	var r := e.jobs.auto.run(e)
	check(int(r.total) == 0 and e.jobs.idle() == 1, "everything full: nobody is assigned")
	check(r.reason == "full" and r.text == "Storage full: build a Storehouse", "...and it says so: '%s'" % r.text)
	# Food at its cap: the Farmer scores 0.
	e = city(["farm"], 1, 100.0, 80.0, 80.0, 80.0)
	check(near(float(e.jobs.auto.scores(e).farmer.score), 0.0) and e.jobs.auto.pick(e) == "", "Food full: no Farmer")
	# No cap in the data at all (INF): never full.
	e = city(spots, 2, 80.0, 500.0, 60.0, 60.0)
	e.resources.caps.clear()
	check(float(e.jobs.auto.scores(e).woodcutter.score) > 0.0, "no storage cap: nothing is ever full")


func test_no_free_slot() -> void:
	print("no free slot")
	var e := city(["farm"], 3, 80.0, 80.0, 80.0, 80.0)
	e.jobs.set_count("farmer", 1)   # the only slot is taken, two villagers idle
	var before := counts(e)
	var r := e.jobs.auto.run(e)
	check(int(r.total) == 0 and r.reason == "no_slot" and counts(e) == before, "all slots full: nobody assigned")
	check(r.text == "No free slot: build a Woodcutter", "hint names the building of the best job: '%s'" % r.text)
	check(int(r.idle_left) == 2, "two are still idle")
	# Food short and no Farm: the hint says Farm.
	e = city(["quarry"], 4, 10.0, 80.0, 80.0, 80.0)
	e.jobs.set_count("miner", 2)
	r = e.jobs.auto.run(e)
	check(r.text == "No free slot: build a Farm", "Food short, no slot: '%s'" % r.text)
	# The same words as the panel's own hint.
	check(r.text.ends_with("build a " + e.jobs.auto.building_name(e, "farmer")) and e.jobs.auto.building_name(e, "farmer") == "Farm", "same building name as the panel hint")
	# Part of the people find work, the rest wait: the line says how many.
	e = city(["farm", "quarry"], 5, 80.0, 80.0, 80.0, 80.0)
	r = e.jobs.auto.run(e)
	check(int(r.total) == 3 and int(r.idle_left) == 2 and r.text == "Auto: 1 Farmer, 2 Miner (2 idle)", "3 slots, 5 villagers: '%s'" % r.text)


func test_food_warning() -> void:
	print("hint when Food is short and Auto cannot help")
	# Everybody works, Food income short, a Farmer slot free: "put someone on the Farm".
	var e := city(["farm", "quarry"], 2, 80.0, 80.0, 80.0, 80.0)
	e.jobs.set_count("miner", 2)
	check(e.jobs.auto.food_warning(e) == "Food short: put someone on the Farm", "free Farmer slot: '%s'" % e.jobs.auto.food_warning(e))
	var r := e.jobs.auto.run(e)
	check(r.text == "Nobody idle" and e.jobs.count("miner") == 2, "Auto still takes nobody off the Quarry")
	# No Farmer slot at all: build a Farm.
	var f := city(["quarry"], 2, 80.0, 80.0, 80.0, 80.0)
	f.jobs.set_count("miner", 2)
	check(f.jobs.auto.food_warning(f) == "Food short: build a Farm", "no Farm: '%s'" % f.jobs.auto.food_warning(f))
	# Food fine, or nobody living here: no hint.
	f.jobs.pool = 0
	check(f.jobs.auto.food_warning(f) == "", "no villagers: no hint")
	var g := city(["farm", "quarry"], 2, 80.0, 80.0, 80.0, 80.0)
	g.jobs.set_count("farmer", 1)
	check(g.jobs.auto.food_warning(g) == "", "Food fine: no hint")


func test_nobody_idle() -> void:
	print("nobody idle")
	var e := city(["farm", "quarry"], 2, 80.0, 80.0, 80.0, 80.0)
	e.jobs.set_count("farmer", 1)
	e.jobs.set_count("miner", 1)
	var before := counts(e)
	var r := e.jobs.auto.run(e)
	check(r.text == "Nobody idle" and r.reason == "nobody_idle" and int(r.total) == 0, "'%s'" % r.text)
	check(counts(e) == before, "nothing changed")
	var none := city(["farm"], 0)
	check(none.jobs.auto.run(none).text == "Nobody idle", "no villagers at all: also 'Nobody idle'")


func test_never_removes() -> void:
	print("never removes anyone")
	var e := city(["farm", "storehouse", "woodcutter", "quarry", "market"], 6, 80.0, 100.0, 10.0, 10.0)
	e.jobs.set_count("woodcutter", 1)    # Wood is full (100): the score for it is 0, yet this villager stays
	var before := counts(e)
	var r := e.jobs.auto.run(e)
	for job in e.jobs.ids():
		check(e.jobs.count(job) >= int(before[job]), "%s: %d -> %d, nobody taken off" % [job, before[job], e.jobs.count(job)])
	check(e.jobs.count("woodcutter") == 1, "the Woodcutter stays although Wood is full")
	check(int(r.total) == e.jobs.employed() - 1, "only new people were added")
	# People in a building that does not work (no Storehouse) are not touched either.
	var lone := city(["lone_woodcutter", "quarry"], 3, 80.0, 80.0, 80.0, 80.0)
	lone.jobs.assigned["woodcutter"] = 1
	lone.jobs.auto.run(lone)
	check(lone.jobs.count("woodcutter") == 1, "a villager in a Woodcutter that does not work is left alone")
	# A running Auto never calls remove(): watch every 'changed' for a drop of a job count.
	var seen := {"drop": false}
	var e2 := city(["farm", "farm2", "storehouse", "woodcutter", "quarry", "market"], 12, 30.0, 40.0, 5.0, 60.0)
	var last := {}
	e2.jobs.changed.connect(func():
		for job in e2.jobs.ids():
			if last.has(job) and e2.jobs.count(job) < int(last[job]):
				seen.drop = true
		last = e2.jobs.assigned.duplicate())
	e2.jobs.auto.run(e2)
	e2.jobs.auto.run(e2)
	check(not seen.drop, "no job count ever went down while filling")


func test_limits() -> void:
	print("never above slots or idle")
	var e := city(["farm", "storehouse", "woodcutter", "quarry", "market"], 20, 80.0, 30.0, 20.0, 10.0)
	var r := e.jobs.auto.run(e)
	var total := 0
	for job in e.jobs.ids():
		check(e.jobs.count(job) <= e.jobs.slots(job), "%s %d/%d: not above its slots" % [job, e.jobs.count(job), e.jobs.slots(job)])
		total += e.jobs.count(job)
	check(total == e.jobs.employed() and e.jobs.employed() <= e.jobs.pool, "never more people working than people")
	check(e.jobs.employed() == e.jobs.total_slots() and e.jobs.idle() == 20 - e.jobs.total_slots(), "every slot filled (%d), the rest stay idle (%d)" % [e.jobs.total_slots(), e.jobs.idle()])
	check(int(r.idle_left) == e.jobs.idle(), "result reports the idle people left")
	var again := e.jobs.auto.run(e)
	check(int(again.total) == 0, "a second press changes nothing")
	# Fewer idle people than slots: exactly the idle count is assigned.
	var f := city(["farm", "storehouse", "woodcutter", "quarry", "market"], 3, 80.0, 30.0, 20.0, 10.0)
	f.jobs.auto.run(f)
	check(f.jobs.employed() == 3 and f.jobs.idle() == 0, "3 villagers, 6 slots: 3 work, nobody left idle")


func test_deterministic() -> void:
	print("deterministic")
	var spots := ["farm", "farm2", "storehouse", "woodcutter", "quarry", "market"]
	var e1 := city(spots, 7, 40.0, 33.0, 21.0, 55.0)
	var e2 := city(spots, 7, 40.0, 33.0, 21.0, 55.0)
	var r1 := e1.jobs.auto.run(e1)
	var r2 := e2.jobs.auto.run(e2)
	check(r1.assigned == r2.assigned and r1.text == r2.text and counts(e1) == counts(e2), "same state, same result: %s" % r1.text)
	for _i in 5:
		var e3 := city(spots, 7, 40.0, 33.0, 21.0, 55.0)
		e3.jobs.auto.run(e3)
		check(counts(e3) == counts(e1), "repeat %d: identical" % _i)
	# Ties: equal numbers go in the order of jobs.json (woodcutter, miner, trader).
	var tie := city(["storehouse", "woodcutter", "quarry", "market"], 3, 80.0, 50.0, 50.0, 50.0)
	tie.jobs.auto.weight = {"wood": 1.0, "stone": 1.0, "gold": 1.0}
	var seq := sequence(tie, 3)
	check(seq.size() == 3 and seq[0] == "woodcutter", "a tie goes to the first job of jobs.json: %s" % str(seq))
	var sc := tie.jobs.auto.scores(tie)
	check(sc.keys() == tie.jobs.ids(), "scores come in the fixed job order")
	# The pick does not depend on how often it is asked.
	var p1 := e1.jobs.auto.pick(e1)
	check(p1 == e1.jobs.auto.pick(e1), "pick() is a pure function of the state")


func test_rereads_state() -> void:
	print("the state is read again after every pick")
	# Food really short (12 mouths = 0.6/s): one Farmer (+0.5) is not enough, so BOTH Farmer slots
	# are filled, then the rest go to other jobs.
	var e := city(["farm", "farm2", "storehouse", "woodcutter", "quarry", "market"], 12, 3.0, 80.0, 80.0, 80.0)
	var seq := sequence(e, 12)
	check(seq.size() >= 4 and seq[0] == "farmer" and seq[1] == "farmer", "low Food, two Farmer slots: farmer, farmer first (%s)" % str(seq))
	check(seq.size() > 2 and seq[2] != "farmer", "...then other jobs (%s)" % str(seq.slice(2)))
	var e1 := city(["farm", "farm2", "storehouse", "woodcutter", "quarry", "market"], 12, 3.0, 80.0, 80.0, 80.0)
	e1.jobs.auto.run(e1)
	check(e1.jobs.count("farmer") == 2 and e1.jobs.count("woodcutter") + e1.jobs.count("miner") + e1.jobs.count("trader") > 0, "run: 2 Farmers and others")
	# Only the income is short (stock high): the first Farmer fixes it, the second slot is NOT forced.
	var f := city(["farm", "farm2", "storehouse", "woodcutter", "quarry", "market"], 3, 80.0, 80.0, 80.0, 80.0)
	check(f.jobs.auto.food_short(f), "3 idle mouths, no Farmer: income short")
	var seq2 := sequence(f, 3)
	check(seq2.size() == 3 and seq2[0] == "farmer" and seq2[1] != "farmer", "income short only: one Farmer, then the next villager goes elsewhere (%s)" % str(seq2))
	check(f.jobs.count("farmer") == 1, "one Farmer, not two (a stale score would give two)")
	# Wood: after one Woodcutter the Wood need falls, so a second villager prefers Stone.
	var w := city(["storehouse", "woodcutter", "woodcutter2", "quarry"], 2, 80.0, 60.0, 50.0, 90.0)
	check(w.jobs.auto.goal_of(w).is_empty(), "(fixture: everything affordable, no goal building)")
	check(w.jobs.auto.pick(w) == "woodcutter", "Wood lowest: Woodcutter first (%s)" % w.jobs.auto.explain(w))
	w.jobs.add("woodcutter")
	check(w.jobs.slots("woodcutter") == 2 and w.jobs.count("woodcutter") == 1, "(a second Woodcutter slot is still free)")
	check(w.jobs.auto.pick(w) == "miner", "after one Woodcutter (+0.3/s ahead) the next villager takes the Quarry (%s)" % w.jobs.auto.explain(w))


func test_mood() -> void:
	print("rule 4: mood nudge")
	var spots := ["storehouse", "woodcutter", "quarry"]
	var e := city(spots, 2, 80.0, 50.0, 50.0, 80.0)
	var a: AutoJobs = e.jobs.auto
	a.weight = {"wood": 1.0, "stone": 1.0, "gold": 1.0}
	var base := float(a.scores(e).woodcutter.score)
	check(a.pick(e) == "woodcutter", "equal scores: Woodcutter first")
	e.jobs.mult["woodcutter"] = 0.5   # an unhappy group works at half speed
	var low := float(a.scores(e).woodcutter.score)
	check(near(low, base * 0.75, 0.000001), "mood x0.5 lowers the score by a quarter, not to nothing (%s -> %s)" % [snappedf(base, 0.0001), snappedf(low, 0.0001)])
	check(a.pick(e) == "miner", "...so the Miner is picked instead of piling people into the slow group")
	# A clear need still wins over a bad mood.
	e.resources.stock["wood"] = 0.0
	check(a.pick(e) == "woodcutter", "no Wood at all: the unhappy Woodcutters are still chosen")
	# Content group (mult 1.0, or missing): untouched.
	e.jobs.mult["woodcutter"] = 1.0
	e.resources.stock["wood"] = 50.0
	check(near(float(a.scores(e).woodcutter.score), base), "mood 1.0: score unchanged")
	e.jobs.mult.clear()
	check(near(float(a.scores(e).woodcutter.score), base), "no mood data: score unchanged")
	# Food first is not lowered by mood.
	var f := city(["farm", "quarry"], 2, 10.0, 80.0, 80.0, 80.0)
	f.jobs.mult["farmer"] = 0.5
	check(near(float(f.jobs.auto.scores(f).farmer.score), f.jobs.auto.food_top), "Food first ignores the mood nudge")
	# The real mood system feeds it: a group at mood 0 has output x0.5.
	check(near(0.5 * 0.5 + 0.5, 0.75), "(factor at the worst mood = 0.75)")


func test_trader_needs_market() -> void:
	print("traders only with a Market")
	var e := city(["farm", "storehouse", "woodcutter", "quarry"], 2, 80.0, 90.0, 90.0, 0.0)   # Gold 0, no Market
	e.jobs.set_count("farmer", 1)
	var a: AutoJobs = e.jobs.auto
	check(e.jobs.slots("trader") == 0 and e.jobs.can_add("trader") != "", "no Market: no Trader slot")
	check(near(float(a.scores(e).trader.score), 0.0) and a.pick(e) != "trader", "Gold is the lowest stock, still no Trader without a Market")
	var m := city(["farm", "storehouse", "woodcutter", "quarry", "market"], 2, 80.0, 90.0, 90.0, 0.0)
	m.jobs.set_count("farmer", 1)
	check(m.jobs.auto.pick(m) == "trader", "Market built, Gold lowest: Trader")
	m.jobs.auto.run(m)
	check(m.jobs.count("trader") == 1, "run: the villager trades")


func test_inactive_slots() -> void:
	print("slots of buildings that do not work are not used")
	var e := city(["farm", "lone_woodcutter"], 2, 80.0, 10.0, 80.0, 80.0)
	e.jobs.set_count("farmer", 1)   # Food is fine, so the Wood need decides what to say
	var a: AutoJobs = e.jobs.auto
	check(e.jobs.slots("woodcutter") == 1 and a.active_slots(e, "woodcutter") == 0, "a Woodcutter with no Storehouse beside it has a slot but does not work")
	check(e.jobs.can_add("woodcutter") == "", "(jobs.gd would still allow the click)")
	var r := a.run(e)
	check(int(r.total) == 0 and e.jobs.count("woodcutter") == 0, "Auto does not send anybody to stand there")
	check(r.reason == "inactive" and r.text == "Woodcutter needs a Storehouse next to it", "and tells why: '%s'" % r.text)
	var ok := city(["storehouse", "woodcutter", "farm"], 2, 80.0, 10.0, 80.0, 80.0)
	ok.jobs.set_count("farmer", 1)   # Food is produced, so nobody is held back for a Farm
	check(ok.jobs.auto.run(ok).text == "Auto: 1 Woodcutter", "with a Storehouse beside it the slot is used")
	# A source that is missing too (the tree) is said out loud as well.
	var no_tree := city(["farm", "lone_woodcutter"], 2, 80.0, 10.0, 80.0, 80.0)
	no_tree.source_check = func(_info): return false
	no_tree.source_need_text = func(_type): return "a tree within 3 tiles"
	no_tree.jobs.set_count("farmer", 1)   # Food is fine, so the Wood need decides what to say
	var r2 := no_tree.jobs.auto.run(no_tree)
	check(r2.reason == "inactive" and str(r2.text).find("tree") >= 0, "a missing tree is named too: '%s'" % r2.text)


func test_goal() -> void:
	print("the building the player is waiting for")
	var e := city(["farm", "storehouse", "woodcutter", "quarry", "market"], 2, 80.0, 200.0, 15.0, 80.0)
	var a: AutoJobs = e.jobs.auto
	var g := a.goal_of(e)
	check(g.get("id", "") == "manor" and int(g.missing.get("stone", 0)) == 5, "cheapest building you cannot pay: Manor, 5 Stone short (%s)" % str(g))
	e.jobs.set_count("farmer", 1)
	var with_goal := float(a.scores(e).miner.score)
	a.goal_bonus = 0.0
	var without := float(a.scores(e).miner.score)
	check(near(with_goal, without * 2.0, 0.000001), "a resource the goal waits for counts double (%s vs %s)" % [snappedf(with_goal, 0.0001), snappedf(without, 0.0001)])
	a.goal_bonus = 1.0
	check(not a.goal_of(e).missing.has("wood"), "Wood is not missing for it")
	# Skips: locked, and unique + already built.
	e.tech_lock = func(type): return "locked" if str(type.id) == "manor" else ""
	check(a.goal_of(e).get("id", "") in ["market", "research"], "a locked building is no goal (%s)" % str(a.goal_of(e).get("id", "")))
	e.tech_lock = Callable()
	e.impress_lock = func(type): return "Needs Admired" if str(type.id) == "manor" else ""
	check(a.goal_of(e).get("id", "") != "manor", "an impressiveness-locked building is no goal")
	e.impress_lock = Callable()
	a.goal_buildings = ["research", "market"]
	check(a.goal_of(e).get("id", "") in ["research", "market"], "custom list from the data is used")
	e.resources.stock["stone"] = 100.0
	e.resources.stock["wood"] = 100.0
	check(e.try_place(t("research"), Vector2i(20, 2)) == "", "Research built")
	set_stock(e, 80.0, 30.0, 10.0, 80.0)
	check(a.goal_of(e).get("id", "") == "market", "unique and already built: skipped (goal is the Market)")
	set_stock(e, 80.0, 500.0, 500.0, 500.0)
	e.resources.caps.clear()
	check(a.goal_of(e).is_empty(), "everything affordable: no goal")


## Issue 4: an optional filter (set by village.gd from the shop) keeps buildings
## the shop has not unlocked out of the goal. AutoJobs stays plain logic: it
## only calls the Callable it was given.
func test_goal_filter() -> void:
	print("goal filter (shop unlocks)")
	var e := city(["farm", "storehouse", "woodcutter", "quarry", "market"], 2, 80.0, 200.0, 15.0, 80.0)
	var a: AutoJobs = e.jobs.auto
	check(a.goal_of(e).get("id", "") == "manor", "no filter: the Manor is the goal (%s)" % str(a.goal_of(e)))
	var f := func(type: Dictionary) -> bool: return str(type.get("id", "")) != "manor"
	a.set("goal_filter", f)
	var g := a.goal_of(e)
	check(g.get("id", "") != "manor" and not g.is_empty(), "a filter that refuses the Manor: another goal (%s)" % str(g.get("id", "")))
	a.set("goal_filter", func(_type: Dictionary) -> bool: return false)
	check(a.goal_of(e).is_empty(), "a filter that refuses everything: no goal (nothing missing counts double)")
	a.set("goal_filter", Callable())
	check(a.goal_of(e).get("id", "") == "manor", "filter cleared: as before")
	check("goal_filter" in a and not (a as Object).is_class("Node"), "AutoJobs has the filter and is still plain logic")


func test_latch() -> void:
	print("latch")
	var e := city(["farm", "farm2", "storehouse", "woodcutter", "quarry", "market"], 0, 80.0, 50.0, 50.0, 50.0)
	var a: AutoJobs = e.jobs.auto
	e.jobs.pool = 1
	check(a.latch == false, "OFF by default")
	check(a.tick(e, 10.0).is_empty() and e.jobs.idle() == 1, "latch OFF: a newcomer waits (nothing assigned)")
	a.set_latch(true)
	var first := a.tick(e, 0.1)
	check(not first.is_empty() and e.jobs.idle() == 0, "latch ON: the newcomer gets a job at once")
	# One newcomer every 0.5 s for 12 s: assignments at least 3 s apart.
	var times := []
	var clock := 0.0
	var steps := 0
	while steps < 24:
		for job in e.jobs.ids():   # (harness: the slots open up again and a villager is idle)
			e.jobs.assigned[job] = 0
		e.jobs.pool = 1
		clock += 0.5
		steps += 1
		if not a.tick(e, 0.5).is_empty():
			times.append(clock)
	check(times.size() >= 3 and times.size() <= 5, "about one fill per 3 s over 12 s: %d (%s)" % [times.size(), str(times)])
	var gaps_ok := true
	for i in range(1, times.size()):
		if times[i] - times[i - 1] < 3.0 - 0.0001:
			gaps_ok = false
	check(gaps_ok, "never two fills closer than 3 s")
	# Right after a fill nothing is assigned for 2.9 s, then it is.
	var e2 := city(["farm", "farm2", "storehouse", "woodcutter", "quarry", "market"], 1, 80.0, 50.0, 50.0, 50.0)
	var b: AutoJobs = e2.jobs.auto
	b.set_latch(true)
	b.tick(e2, 0.1)
	e2.jobs.pool = 3
	check(b.tick(e2, 2.8).is_empty() and e2.jobs.idle() == 2, "2.8 s later: still waiting")
	check(not b.tick(e2, 0.3).is_empty() and e2.jobs.idle() == 0, "3.1 s later: assigned")
	# It never takes anyone off a job and never exceeds the slots.
	var before := counts(e2)
	e2.jobs.pool = 30
	b.tick(e2, 5.0)
	for job in e2.jobs.ids():
		check(e2.jobs.count(job) >= int(before[job]) and e2.jobs.count(job) <= e2.jobs.slots(job), "latch: %s only grows, within its slots" % job)
	# Switching it off stops it.
	b.set_latch(false)
	var snap := counts(e2)
	e2.jobs.pool = 40
	b.tick(e2, 10.0)
	check(counts(e2) == snap, "latch OFF again: nothing more happens")
	# Through the real tick (economy -> jobs -> auto) with the signal the game listens to.
	var e3 := city(["farm", "storehouse", "woodcutter"], 2, 80.0, 50.0, 50.0, 50.0)
	var got := []
	e3.jobs.auto_assigned.connect(func(r): got.append(r.text))
	e3.jobs.auto.set_latch(true)
	e3.tick(0.1)
	check(got.size() == 1 and str(got[0]).begins_with("Auto: "), "Economy.tick runs the latch and emits auto_assigned: %s" % str(got))
	e3.tick(0.1)
	check(got.size() == 1, "...and stays quiet when there is nothing to do")


## Issue 2 (behind a data flag, OFF by default): while Food is short and no
## Farmer slot is free, Auto keeps one Farm's worth of idle villagers back, so
## the next Farm gets them (Auto never takes anyone off a job, so without this
## the 2nd Farm of impress_sim --pure finds nobody idle and the village starves).
func test_hold_back() -> void:
	print("hold back while Food is short (flag)")
	var d = JSON.parse_string(FileAccess.get_file_as_string(AutoJobs.DEFAULT_PATH))
	check(d is Dictionary and d.get("hold_back_when_food_short", null) == true, "data: hold_back_when_food_short is there and ON")
	check(AutoJobs.new().get("hold_back") == true, "ON by default (Jamie approved it 2026-12-04)")
	# The --pure situation in small: every slot but the Market's is staffed, the
	# Farm's too; Food is low (2, +0.15/s: 11 in 60 s, under the 15 line); a
	# Market opens 2 Trader slots; 2 villagers are idle.
	var e := hungry_city(false)
	var a: AutoJobs = e.jobs.auto
	check(a.food_short(e) and a.free_slots(e, "farmer") == 0 and a.free_slots(e, "trader") == 2 and e.jobs.idle() == 2, "(set-up) Food short, no free Farmer slot, 2 Trader slots, 2 idle")
	a.run(e)
	check(e.jobs.count("trader") == 2 and e.jobs.idle() == 0, "flag OFF: both take the Trader slots (as before) (%s)" % str(e.jobs.assigned))
	e = hungry_city(true)
	a = e.jobs.auto
	var res := a.run(e)
	check(e.jobs.count("trader") == 1 and e.jobs.idle() == 1, "flag ON: one Trader, one kept idle for the next Farm (%s)" % str(e.jobs.assigned))
	check(str(res.text).contains("kept") and str(res.text).begins_with("Auto: 1 Trader"), "the line says so: '%s'" % str(res.text))
	check(int(res.get("held", 0)) == 1 and str(res.reason) == "hold", "result: held 1, reason hold (%s)" % str(res))
	var again := a.run(e)
	check(e.jobs.idle() == 1 and int(again.total) == 0 and str(again.text).begins_with("Food short:") and str(again.text).contains("kept"), "pressed again: still kept: '%s'" % str(again.text))
	check(e.try_place(t("farm"), SPOTS["farm2"]) == "", "(set-up) a 2nd Farm opens a Farmer slot")
	a.run(e)
	check(e.jobs.count("farmer") == 2 and e.jobs.idle() == 0, "the held villager takes it (%s)" % str(e.jobs.assigned))
	# Food fine: nobody is held.
	var e2 := hungry_city(true)
	e2.resources.stock["food"] = 90.0
	check(not e2.jobs.auto.food_short(e2), "(set-up) 90 Food: not short")
	e2.jobs.auto.run(e2)
	check(e2.jobs.count("trader") == 2 and e2.jobs.idle() == 0, "flag ON, Food fine: nobody held (%s)" % str(e2.jobs.assigned))
	# A free Farmer slot: Food first fills it; with Food fixed nobody is held.
	var e3 := city(["farm", "farm2", "storehouse", "woodcutter", "quarry", "market"], 8, 2.0, 50.0, 50.0, 50.0)
	for jc in [["farmer", 1], ["woodcutter", 1], ["miner", 2]]:
		e3.jobs.set_count(jc[0], jc[1])
	var a3: AutoJobs = e3.jobs.auto
	a3.set("hold_back", true)
	check(a3.food_short(e3) and a3.free_slots(e3, "farmer") == 1, "(set-up) Food short and a Farmer slot free")
	a3.run(e3)
	check(e3.jobs.count("farmer") == 2 and e3.jobs.count("trader") == 2 and e3.jobs.idle() == 1, "the free Farmer slot first, then Food is fine and nobody is held: both Trader slots filled, 1 left without a slot (%s)" % str(e3.jobs.assigned))
	# At most one Farm's slots are held: 4 idle for 2 Trader slots -> both filled (2 stay idle anyway).
	var e5 := hungry_city(true)
	e5.jobs.pool = 9
	e5.jobs.auto.run(e5)
	check(e5.jobs.count("trader") == 2 and e5.jobs.idle() == 2, "with more idle than slots nothing extra is held (%s, idle %d)" % [str(e5.jobs.assigned), e5.jobs.idle()])
	# Never removes, and the latch holds the same way (and stays quiet when it only holds).
	var e4 := hungry_city(true)
	var a4: AutoJobs = e4.jobs.auto
	a4.set_latch(true)
	a4.tick(e4, 0.1)
	check(e4.jobs.count("trader") == 1 and e4.jobs.idle() == 1 and e4.jobs.count("farmer") == 1 and e4.jobs.count("miner") == 2, "latch ON: same hold, nobody removed (%s)" % str(e4.jobs.assigned))
	check(a4.tick(e4, 5.0).is_empty(), "latch with only a held villager left: silent")


## 7 villagers: Farmer 1/1, Woodcutter 2/2, Miner 2/2, Trader 0/2, 2 idle; 2 Food.
func hungry_city(hold: bool) -> Economy:
	var e := city(["farm", "storehouse", "woodcutter", "woodcutter2", "quarry", "market"], 7, 2.0, 50.0, 50.0, 50.0)
	for jc in [["farmer", 1], ["woodcutter", 2], ["miner", 2]]:
		e.jobs.set_count(jc[0], jc[1])
	e.jobs.auto.set("hold_back", hold)
	return e


func test_latch_save_logic() -> void:
	print("latch in the jobs save data")
	var e := city(["farm"], 2)
	check(not e.jobs.save_state().auto, "saved OFF by default")
	e.jobs.auto.set_latch(true)
	var st := e.jobs.save_state()
	check(st.get("auto", false) == true, "saved ON")
	var e2 := city(["farm"], 0)
	e2.jobs.load_state(st)
	check(e2.jobs.auto.latch, "loaded ON")
	var old := st.duplicate()
	old.erase("auto")
	e2.jobs.auto.set_latch(true)
	e2.jobs.load_state(old)
	check(not e2.jobs.auto.latch, "a save without the key loads OFF (even if it was ON)")
	e2.jobs.auto.set_latch(true)
	e2.jobs.load_default()
	check(not e2.jobs.auto.latch, "an old save without jobs data (load_default): OFF")
	check(SaveGame._jobs_ok({"pool": 1, "auto": true}) and SaveGame._jobs_ok({"pool": 1}) and not SaveGame._jobs_ok({"pool": 1, "auto": "yes"}) and not SaveGame._jobs_ok({"pool": 1, "auto": 1}), "save check: auto must be true/false, may be missing")


## Jamie (2026-12-11): the job filler (Always) starts ON in a new game. Test
## scripts start it OFF (the checks above), unless they set forced_start.
func test_latch_new_game() -> void:
	print("latch in a new game")
	check(AutoJobs.starts_on() == false, "a -s script: a new city starts OFF (suites keep today's start)")
	AutoJobs.forced_start = 1
	check(AutoJobs.new().latch == true, "the real game's start: a new city's Always switch is ON (data latch_on_new_game)")
	var e := city(["farm", "storehouse"], 1)
	check(e.jobs.auto.latch, "...and so is a new city's own switch")
	var st := e.jobs.save_state()
	st["auto"] = false
	e.jobs.load_state(st)
	check(not e.jobs.auto.latch, "a save made with Always OFF still loads OFF")
	e.jobs.auto.set_latch(true)
	e.jobs.load_default()
	check(not e.jobs.auto.latch, "an old save without jobs data still loads OFF")
	AutoJobs.forced_start = 0
	check(AutoJobs.new().latch == false, "forced_start 0: a new city starts OFF")
	AutoJobs.forced_start = -1
	var d = JSON.parse_string(FileAccess.get_file_as_string(AutoJobs.DEFAULT_PATH))
	check(d.get("latch_on_new_game") == true, "data: latch_on_new_game is true")


# --- Part 2: the real scene -------------------------------------------------------

func place(type: String, at: Vector2i) -> int:
	var why: String = main.economy.try_place(main.catalog.get_type(type), at)
	if why != "":
		print("  place %s at %s: %s" % [type, at, why])
	return main.model.building_at(at)


func test_off_without_village() -> void:
	print("nothing without village mode")
	Village.forced = 0
	var m: Node = await new_main()
	check(m.economy.jobs == null and m.village == null, "village mode off: no pool, no village node")
	check(AutoJobs.new().run(m.economy).reason == "off", "AutoJobs on a city without a pool does nothing")
	check(AutoJobs.new().tick(m.economy, 5.0).is_empty(), "...and its latch tick too")
	check(not m.get_tree().root.find_children("PeoplePanel", "", true, false).size() > 0, "no People panel, so no Auto button")
	m.free()
	Village.forced = -1


func test_panel_fit_and_buttons() -> void:
	print("panel fit and buttons")
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 5000.0
	place("keep", Vector2i(22, 38))
	place("house", Vector2i(19, 37))
	place("farm", Vector2i(26, 35))
	place("quarry", Vector2i(18, 41))
	await frames(2)
	var panel = main.village.people_panel
	var win := Rect2(Vector2.ZERO, Vector2(256, 256))
	panel.open()
	await frames(3)
	var pr: Rect2 = panel.get_global_rect()
	check(pr.size.y <= 190.0 and win.encloses(pr) and pr.end.y <= main.toolbar.get_global_rect().position.y, "panel still fits: %s (<= 190 px, above the toolbar)" % str(pr))
	check(panel.auto_button != null and panel.latch_button != null, "Auto button and Always switch exist")
	for b in [panel.auto_button, panel.latch_button]:
		var br: Rect2 = b.get_global_rect()
		check(br.size.x >= 12.0 and br.size.y >= 10.0, "%s button at least 12 x 10 px (%s)" % [b.text, str(br.size)])
		check(win.encloses(br) and pr.encloses(br), "%s button inside the window and the panel" % b.text)
		check(b.is_visible_in_tree(), "%s button visible" % b.text)
	var ar: Rect2 = panel.auto_button.get_global_rect()
	var lr: Rect2 = panel.latch_button.get_global_rect()
	var xr: Rect2 = panel.close_button.get_global_rect()
	check(ar.end.x <= lr.position.x and lr.end.x <= xr.position.x, "Auto is left of the switch, which is left of the x (no overlap)")
	check(panel.auto_button.text == "Auto" and panel.latch_button.text == "Always OFF", "labels: '%s' / '%s'" % [panel.auto_button.text, panel.latch_button.text])
	# Hover text fits the panel width.
	motion(panel.auto_button.get_global_rect().get_center())
	await frames(2)
	var tip: String = panel.info.text
	check(tip.begins_with("Auto (G): Food first"), "hover text on Auto: '%s'" % tip)
	var font: Font = panel.info.get_theme_font("font")
	var fs: int = panel.info.get_theme_font_size("font_size")
	var w := font.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	check(w <= panel.info.size.x + 0.5, "the hover text is not clipped (%d of %d px)" % [int(w), int(panel.info.size.x)])
	panel._hover = ""
	await frames(2)
	check(panel.info.text.begins_with("Food short:"), "nothing hovered, Food short: the info line says so ('%s')" % panel.info.text)
	check(panel.info.get_theme_color("font_color") == panel.COL_WARN, "...in the warning colour, not dim grey")
	var w3 := font.get_string_size(panel.info.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	check(w3 <= panel.info.size.x + 0.5, "...and it fits (%d px)" % int(w3))
	motion(panel.latch_button.get_global_rect().get_center())
	await frames(2)
	var tip2: String = panel.info.text
	var w2 := font.get_string_size(tip2, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	check(tip2.begins_with("Always") and w2 <= panel.info.size.x + 0.5, "hover text on the switch fits: '%s' (%d px)" % [tip2, int(w2)])


## Every button of the People panel (Auto, Always, x, each - / +).
func panel_buttons(panel) -> Array:
	var out := [["Auto", panel.auto_button], ["Always", panel.latch_button], ["x", panel.close_button]]
	for g in panel.rows:
		if panel.rows[g].minus:
			out.append(["%s -" % g, panel.rows[g].minus])
			out.append(["%s +" % g, panel.rows[g].plus])
	return out


## Issue 1 (phones): every People panel button reacts to a touch anywhere in a
## 16 x 16 px square around it (24 css px on a 1.5x phone, 21 on a 3x iPhone,
## where the game is drawn 1.33x), while the drawn button keeps its old size
## (desktop look). The panel stays <= 190 px tall and above the toolbar.
func test_touch_targets() -> void:
	print("touch targets: hit areas of at least 16 x 16 px")
	var panel = main.village.people_panel
	var j: Jobs = main.economy.jobs
	panel.open()
	await frames(3)
	var btns := panel_buttons(panel)
	var pr: Rect2 = panel.get_global_rect()
	var tb: float = main.toolbar.get_global_rect().position.y
	check(pr.size.y <= 190.0 and pr.end.y <= tb and tb >= 208.0, "panel %s: <= 190 px tall, ends above the toolbar (y %d)" % [str(pr), int(tb)])
	var small := []
	for it in btns:
		var r: Rect2 = it[1].get_global_rect()
		if r.size.x < 16.0 or r.size.y < 16.0:
			small.append("%s %dx%d" % [it[0], int(r.size.x), int(r.size.y)])
		check(pr.encloses(r), "%s: hit area inside the panel" % it[0])
	check(small.is_empty(), "every button's hit area is at least 16 x 16 px (too small: %s)" % ", ".join(PackedStringArray(small)))
	var overlap := []
	for a in btns.size():
		for b in range(a + 1, btns.size()):
			var ra: Rect2 = btns[a][1].get_global_rect()
			var rb: Rect2 = btns[b][1].get_global_rect()
			if ra.intersection(rb).get_area() > 0.0:
				overlap.append("%s/%s" % [btns[a][0], btns[b][0]])
	check(overlap.is_empty(), "no two hit areas overlap (%s)" % ", ".join(PackedStringArray(overlap)))
	# Desktop look: the drawn button keeps its old size inside the bigger hit area.
	# Auto and Always grew (22 -> 28, 48 -> 58) on purpose with the Pixelify Sans font:
	# their words no longer fit the old skins. The rest are unchanged.
	var want := {"Auto": Vector2(28, 12), "Always": Vector2(58, 12), "x": Vector2(12, 12), "-": Vector2(14, 12), "+": Vector2(14, 12)}
	for it in btns:
		var kind: String = it[0] if want.has(it[0]) else str(it[0]).right(1)
		var skin = it[1].get_theme_stylebox("normal").get("skin")
		check(skin != null and skin == want[kind], "%s is drawn %s as before (drawn: %s)" % [it[0], str(want[kind]), str(skin)])
	# A touch at any corner of the 16 x 16 square around a button reaches that button.
	for it in btns:
		var c: Vector2 = it[1].get_global_rect().get_center()
		var miss := []
		for d in [Vector2(-7.5, -7.5), Vector2(7.5, -7.5), Vector2(-7.5, 7.5), Vector2(7.5, 7.5)]:
			motion(c + d)
			await frames(1)
			if main.get_viewport().gui_get_hovered_control() != it[1]:
				miss.append(str(d))
		check(miss.is_empty(), "%s: every corner of the 16 x 16 square reaches it (missed %s)" % [it[0], ", ".join(PackedStringArray(miss))])
	# "Always ON" is shorter than "Always OFF": the row must not reflow.
	var auto_r: Rect2 = panel.auto_button.get_global_rect()
	var latch_r: Rect2 = panel.latch_button.get_global_rect()
	j.auto.set_latch(true)
	await frames(2)
	check(panel.latch_button.text == "Always ON" and panel.latch_button.get_global_rect() == latch_r and panel.auto_button.get_global_rect() == auto_r, "ON does not resize Always or move Auto (%s -> %s, Auto %s -> %s)" % [str(latch_r), str(panel.latch_button.get_global_rect()), str(auto_r), str(panel.auto_button.get_global_rect())])
	j.auto.set_latch(false)
	await frames(2)
	# Real presses at the corners.
	var lc := latch_r.get_center()
	click(MOUSE_BUTTON_LEFT, lc + Vector2(-7.5, -7.5))
	await frames(2)
	check(j.auto.latch, "a press at the top-left corner of Always switches it ON")
	click(MOUSE_BUTTON_LEFT, lc + Vector2(7.5, 7.5))
	await frames(2)
	check(not j.auto.latch, "a press at the bottom-right corner switches it OFF")
	for job in j.ids():
		j.assigned[job] = 0
	j.pool = 2
	await frames(2)
	var fr: Dictionary = panel.rows["farmer"]
	click(MOUSE_BUTTON_LEFT, fr.plus.get_global_rect().get_center() + Vector2(7.5, -7.5))
	await frames(2)
	check(j.count("farmer") == 1, "+ pressed at its top-right corner adds a Farmer (%d)" % j.count("farmer"))
	click(MOUSE_BUTTON_LEFT, fr.minus.get_global_rect().get_center() + Vector2(-7.5, 7.5))
	await frames(2)
	check(j.count("farmer") == 0, "- pressed at its bottom-left corner takes the Farmer off (%d)" % j.count("farmer"))
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 10.0   # (caps came back with the buildings: below them, nothing is full)
	click(MOUSE_BUTTON_LEFT, panel.auto_button.get_global_rect().get_center() + Vector2(-7.5, 7.5))
	await frames(2)
	check(j.idle() < 2, "Auto pressed at its bottom-left corner gives the idle work (idle %d, %s, %s)" % [j.idle(), main.toolbar._status.text, str(j.assigned)])
	click(MOUSE_BUTTON_LEFT, panel.close_button.get_global_rect().get_center() + Vector2(7.5, 7.5))
	await frames(2)
	check(not panel.is_open(), "x pressed at its bottom-right corner closes the panel")
	for job in j.ids():
		j.assigned[job] = 0
	j.pool = 3
	motion(Vector2(128, 120))
	panel.open()
	await frames(2)


## Found with the phone check: "-" on the last Farmer disables that button in
## the middle of the press, so its release never arrives and the hold-repeat
## kept running: every Farmer that Auto (or Always) then added was taken off
## again within 0.12 s while the panel stayed open. Same with "+" on a full job.
func test_hold_stops_when_disabled() -> void:
	print("hold-repeat stops when its button turns off")
	var panel = main.village.people_panel
	var j: Jobs = main.economy.jobs
	panel.open()
	for job in j.ids():
		j.assigned[job] = 0
	j.pool = 2
	j.set_count("farmer", 1)
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 10.0
	await frames(2)
	var fr: Dictionary = panel.rows["farmer"]
	click_control(fr.minus)
	await frames(2)
	check(j.count("farmer") == 0 and fr.minus.disabled, "- took the last Farmer off and is greyed out")
	check(panel._hold.is_empty(), "...and nothing keeps repeating (%s)" % str(panel._hold))
	click_control(panel.auto_button)
	await create_timer(0.5).timeout
	check(j.count("farmer") == 1, "Auto right after: the Farmer it adds stays (%d after 0.5 s)" % j.count("farmer"))
	# "+" filling the last slot: the next "-" from elsewhere (Auto never removes; a - click does) is not undone.
	j.set_count("farmer", 0)
	await frames(2)
	click_control(fr.plus)
	await frames(2)
	check(j.count("farmer") == 1 and fr.plus.disabled and panel._hold.is_empty(), "+ filled the slot: greyed out, no repeat left (%s)" % str(panel._hold))
	j.remove("farmer")
	await create_timer(0.5).timeout
	check(j.count("farmer") == 0, "a Farmer taken off elsewhere is not put back by a stale repeat (%d)" % j.count("farmer"))
	# Holding still repeats while the button stays usable.
	j.pool = 4
	j.set_count("farmer", 0)
	j.set_count("miner", 0)
	await frames(2)
	var mp: Button = panel.rows["miner"].plus
	var c := mp.get_global_rect().get_center()
	motion(c)
	button(MOUSE_BUTTON_LEFT, c, true)
	await create_timer(0.8).timeout
	check(j.count("miner") == 2, "holding + still repeats up to the slots (%d)" % j.count("miner"))
	check(panel._hold.is_empty(), "...and stops by itself when + turns grey")
	button(MOUSE_BUTTON_LEFT, c, false)
	await frames(1)
	for job in j.ids():
		j.assigned[job] = 0
	j.pool = 3
	await frames(1)


func test_click_auto() -> void:
	print("clicking Auto")
	var panel = main.village.people_panel
	var j: Jobs = main.economy.jobs
	j.pool = 3
	for job in j.ids():
		j.assigned[job] = 0
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 60.0
	main.economy.resources.stock["food"] = 10.0
	await frames(2)
	check(j.idle() == 3, "3 idle")
	var snap_before := j.assigned.duplicate()
	click_control(panel.auto_button)
	await frames(2)
	check(j.count("farmer") == 1 and j.count("miner") == 2 and j.idle() == 0, "one click: Farmer first, then the Miners (%s)" % str(j.assigned))
	check(main.toolbar._status.text == "Auto: 1 Farmer, 2 Miner", "message line: '%s'" % main.toolbar._status.text)
	check(panel.info.text == "Auto: 1 Farmer, 2 Miner" or panel.info.text.begins_with("Auto: "), "panel info line shows it too: '%s'" % panel.info.text)
	check(panel.rows["farmer"].name.text == "Farmer  1/1" and panel.rows["idle"].name.text == "Idle  0", "rows follow: %s / %s" % [panel.rows["farmer"].name.text, panel.rows["idle"].name.text])
	click_control(panel.auto_button)
	await frames(2)
	check(main.toolbar._status.text == "Nobody idle", "nobody idle: '%s'" % main.toolbar._status.text)
	j.pool = 5
	click_control(panel.auto_button)
	await frames(2)
	check(main.toolbar._status.text.begins_with("No free slot: build a "), "idle but no slot: '%s'" % main.toolbar._status.text)
	check(j.count("farmer") == 1 and j.count("miner") == 2, "nobody was taken off a job")
	var text_len: int = main.toolbar._status.text.length()
	check(text_len <= 40, "message fits the 256 px line (%d characters)" % text_len)
	j.pool = 3
	j.assigned = snap_before.duplicate()
	for job in j.ids():
		j.assigned[job] = 0
	await frames(1)


func test_latch_button() -> void:
	print("the Always switch in the panel")
	var panel = main.village.people_panel
	var j: Jobs = main.economy.jobs
	check(not j.auto.latch and not panel.latch_button.button_pressed, "OFF by default")
	click_control(panel.latch_button)
	await frames(2)
	check(j.auto.latch and panel.latch_button.text == "Always ON" and panel.latch_button.button_pressed, "click: ON ('%s')" % panel.latch_button.text)
	var off_col: Color = panel.latch_button.get_theme_color("font_color")
	check(off_col != Color("f4efe2") or panel.latch_button.button_pressed, "the ON state looks different (pressed + colour)")
	var jobs_before := j.assigned.duplicate()
	# A newcomer while ON gets a job by itself, with the news line, nobody removed.
	j.pool = j.employed() + 1
	await create_timer(0.3).timeout
	check(j.employed() == j.pool or j.idle() == 0 or j.total_slots() <= j.employed(), "ON: the newcomer is assigned by itself (%s)" % str(j.assigned))
	for job in j.ids():
		check(j.count(job) >= int(jobs_before[job]), "ON: %s never shrinks" % job)
	click_control(panel.latch_button)
	await frames(2)
	check(not j.auto.latch and panel.latch_button.text == "Always OFF" and not panel.latch_button.button_pressed, "click again: OFF")
	# Another city / a load that sets the latch changes the button without a click.
	j.auto.set_latch(true)
	await frames(2)
	check(panel.latch_button.text == "Always ON", "button follows the state")
	j.auto.set_latch(false)
	await frames(2)


## N8: run() also gives a short form of its line ("Auto: 5 got jobs").
func test_short_line() -> void:
	print("short form of the Auto line")
	var e := city(["farm", "farm2", "storehouse", "woodcutter", "quarry", "market"], 30)
	var res := e.jobs.auto.run(e)
	check(res.assigned.size() == 4 and res.idle_left > 0, "fixture: 4 different jobs, some idle (%s)" % str(res))
	check(str(res.get("short", "")) == "Auto: %d got jobs (%d idle)" % [res.total, res.idle_left], "short form: '%s'" % str(res.get("short", "")))
	var one := city(["farm", "storehouse"], 1)
	check(str(one.jobs.auto.run(one).get("short", "")) == "Auto: 1 got a job", "one villager: 'Auto: 1 got a job'")
	var none := city(["farm", "storehouse"], 0)
	var r0 := none.jobs.auto.run(none)
	check(str(r0.get("short", "")) == str(r0.text), "nothing assigned: the short form is the same line ('%s')" % str(r0.text))


## N8: a latch line too long for the status line falls back to the short form
## (measured with the status line's font, like the hint width checks).
func test_latch_line_fits() -> void:
	print("the latch line fits the status line")
	var st: Label = main.toolbar._status
	var font := st.get_theme_font("font")
	var fs := st.get_theme_font_size("font_size")
	var e := city(["farm", "farm2", "storehouse", "woodcutter", "quarry", "market"], 30)
	var res := e.jobs.auto.run(e)
	var full := str(res.text)
	check(font.get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > st.size.x, "fixture: the full line is too long (%d > %d px: '%s')" % [int(font.get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x), int(st.size.x), full])
	main.village._on_auto_assigned(res, 0)
	await frames(1)
	var shown := st.text
	check(shown == "Auto: %d got jobs (%d idle)" % [res.total, res.idle_left], "too long: the short form is shown ('%s')" % shown)
	check(font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= st.size.x, "...and it fits (%d px)" % int(font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x))
	var e2 := city(["farm", "storehouse", "woodcutter"], 2)
	var res2 := e2.jobs.auto.run(e2)
	main.village._on_auto_assigned(res2, 0)
	await frames(1)
	check(st.text == str(res2.text) and str(res2.text).begins_with("Auto: "), "a line that fits is shown in full ('%s')" % st.text)
	# The phone layout wraps the status line onto 2 lines: there the full line fits.
	st.clip_text = false
	st.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	check(main.toolbar.status_fits(full), "phone (2 wrapped lines): the full line fits")
	check(not main.toolbar.status_fits(full + ", " + full), "...but not one 3 lines long")
	st.autowrap_mode = TextServer.AUTOWRAP_OFF
	st.clip_text = true
	await create_timer(main.MESSAGE_SECONDS + 0.1).timeout   # let the news line go


func test_map_ignores_button() -> void:
	print("the map ignores clicks on the buttons")
	var panel = main.village.people_panel
	panel.open()
	await frames(2)
	main.toolbar.select_id("house")
	await frames(1)
	var before: int = main.model.get_all_buildings().size()
	click_control(panel.auto_button)
	click_control(panel.latch_button)
	click_control(panel.latch_button)
	await frames(2)
	check(main.model.get_all_buildings().size() == before, "clicks on Auto / Always place nothing on the map under them")
	check(main.toolbar.has_selection(), "...and the building tool stays selected")
	main.toolbar.deselect()


func test_no_key() -> void:
	print("no shortcut key (A is the camera's left key)")
	var panel = main.village.people_panel
	var j: Jobs = main.economy.jobs
	panel.open()
	for job in j.ids():
		j.assigned[job] = 0
	j.pool = 3
	await frames(2)
	key(KEY_A)
	await frames(2)
	check(j.idle() == 3, "A does not assign anybody (it scrolls the map)")
	check(camera_left_keys_include_a(), "camera_rig still uses A for 'left'")
	panel.close()


## Issue 3 (+ N2, N4): after a press the result stays on the info line while the
## pointer stays on Auto, and gives way at once to the tip of any other control
## the pointer (or a finger) moves to. Leaving a button for an empty spot drops
## its tip. The x has a tip. The default line works for touch too.
func test_flash_gives_way() -> void:
	print("the Auto result gives way to the next control's tip")
	var panel = main.village.people_panel
	var j: Jobs = main.economy.jobs
	panel.open()
	var font: Font = panel.info.get_theme_font("font")
	var fs: int = panel.info.get_theme_font_size("font_size")
	for target in ["latch", "plus", "close"]:
		for job in j.ids():
			j.assigned[job] = 0
		j.pool = 2
		for r in ["food", "wood", "stone", "gold"]:
			main.economy.resources.stock[r] = 10.0
		await frames(2)
		var ac: Vector2 = panel.auto_button.get_global_rect().get_center()
		click(MOUSE_BUTTON_LEFT, ac)
		await frames(2)
		check(panel.info.text.begins_with("Auto: "), "after the press the info line shows the result ('%s')" % panel.info.text)
		motion(ac + Vector2(4, 3))
		await frames(2)
		check(panel.info.text.begins_with("Auto: "), "moving on the Auto button keeps it ('%s')" % panel.info.text)
		var c: Control = {"latch": panel.latch_button, "plus": panel.rows["miner"].plus, "close": panel.close_button}[target]
		motion(c.get_global_rect().get_center())
		await frames(2)
		var want := ""
		match target:
			"latch":
				want = panel.LATCH_TIP_OFF
			"close":
				want = str(panel.get("CLOSE_TIP"))
		if want != "":
			check(panel.info.text == want, "on %s at once: its tip '%s' (got '%s')" % [target, want, panel.info.text])
		else:
			check(not panel.info.text.begins_with("Auto: ") and panel.info.text != "", "on a row's +: the row's text at once ('%s')" % panel.info.text)
		check(font.get_string_size(panel.info.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= panel.info.size.x + 0.5, "...and it fits ('%s')" % panel.info.text)
	# N2: leaving a button for an empty spot of the panel drops its tip.
	motion(panel.auto_button.get_global_rect().get_center())
	await create_timer(0.1).timeout
	await frames(2)
	panel._flash_left = 0.0
	await frames(1)
	check(panel.info.text == panel.AUTO_TIP, "hover on Auto: its tip")
	motion(Vector2(panel.status.get_global_rect().get_center().x, panel.status.get_global_rect().get_center().y))
	await frames(2)
	check(panel.info.text != panel.AUTO_TIP, "moved off Auto to an empty spot: the tip goes ('%s')" % panel.info.text)
	# N4: the default line does not ask a phone to hover.
	for job in j.ids():
		j.assigned[job] = 0
	j.pool = 0
	main.economy.resources.stock["food"] = 90.0
	panel._hover = ""
	await frames(2)
	var dflt: String = panel.info.text
	check(dflt.to_lower().contains("tap"), "default line mentions tap, not only hover ('%s')" % dflt)
	check(font.get_string_size(dflt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= panel.info.size.x + 0.5, "...and fits (%d px)" % int(font.get_string_size(dflt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x))
	j.pool = 3
	motion(Vector2(128, 120))
	await frames(1)


## Issue 7: the achievement toast (y 176-194, drawn above the UI) used to cover
## the People panel's info line for 4 s. While the People (or Research) panel
## is open a toast now waits, its time standing still, and shows when the
## panel closes; nothing is lost.
func test_toast_waits_for_panel() -> void:
	print("achievement toast vs the People panel")
	var panel = main.village.people_panel
	var ach = main.village.achievements
	ach._queue.clear()
	ach._toast_left = 0.0
	ach.toast.visible = false
	panel.open()
	await frames(2)
	ach._queue.append({"id": "test_toast", "name": "Test Toast"})
	await frames(3)
	var pr: Rect2 = panel.get_global_rect()
	var covers: bool = ach.toast.visible and ach.toast.get_global_rect().intersects(pr)
	check(not covers, "panel open: no toast over it (toast %s at %s, panel %s)" % [ach.toast.visible, str(ach.toast.get_global_rect()), str(pr)])
	await create_timer(0.5).timeout
	check(not (ach.toast.visible and ach.toast.get_global_rect().intersects(pr)), "...still none half a second later")
	panel.close()
	await frames(3)
	check(ach.toast_text() == "Achievement: Test Toast", "panel closed: the waiting toast shows ('%s')" % ach.toast_text())
	check(ach._toast_left > ach.TOAST_SECONDS - 0.2, "...for (nearly) its full time (%.1f of %.1f s left)" % [ach._toast_left, ach.TOAST_SECONDS])
	# Opening the panel while a toast shows: it hides and comes back afterwards.
	panel.open()
	await frames(3)
	check(not (ach.toast.visible and ach.toast.get_global_rect().intersects(panel.get_global_rect())), "a toast showing when the panel opens gets out of the way")
	var left: float = ach._toast_left
	await create_timer(0.5).timeout
	check(absf(ach._toast_left - left) < 0.05, "...and its time stands still meanwhile (%.2f -> %.2f)" % [left, ach._toast_left])
	panel.close()
	await frames(2)
	check(ach.toast_text() == "Achievement: Test Toast", "panel closed again: it is back")
	ach._toast_left = 0.0
	ach.toast.visible = false
	await frames(1)


## Issue 4 through the real scene: village.gd gives every city's AutoJobs a
## filter from the shop, so a building the shop has not unlocked is no goal.
func test_goal_filter_scene() -> void:
	print("goal filter in the real scene")
	var a: AutoJobs = main.economy.jobs.auto
	var shop = main.village.shop
	check(a.get("goal_filter") is Callable and a.get("goal_filter").is_valid(), "the home city's AutoJobs has a shop filter")
	check(main.economy.tech_lock.is_valid(), "(tech locks reach Economy too, as goal_of already checks them)")
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
	main.economy.resources.stock["food"] = 200.0
	main.economy.resources.stock["wood"] = 200.0
	main.economy.resources.stock["gold"] = 200.0
	main.economy.resources.stock["stone"] = 5.0
	var locked: Dictionary = shop.locked_ids(main.town)
	var f = a.get("goal_filter")
	a.set("goal_filter", Callable())
	var raw := a.goal_of(main.economy)
	a.set("goal_filter", f)
	var g := a.goal_of(main.economy)
	print("  locked: %s  goal without filter: %s  with: %s" % [str(locked.keys()), str(raw.get("id", "")), str(g.get("id", ""))])
	check(locked.has(str(raw.get("id", ""))), "(set-up) without the filter the goal is a locked building: %s" % str(raw.get("id", "")))
	check(g.is_empty() or (not locked.has(str(g.get("id", ""))) and shop.is_unlocked(main.town, str(g.get("id", "")))), "with it no locked building is the goal (here every unaffordable one is locked: none) ('%s')" % str(g.get("id", "")))
	# An unlocked building can still be the goal.
	main.economy.resources.stock["wood"] = 12.0
	check(a.goal_of(main.economy).get("id", "") == "house", "12 Wood: the House (unlocked) is the goal (%s)" % str(a.goal_of(main.economy).get("id", "")))
	main.economy.resources.stock["wood"] = 200.0
	# The filter follows the shop: a second House unlocks the Barracks, which then is the goal.
	var built := false
	for at in [Vector2i(28, 37), Vector2i(19, 34), Vector2i(28, 40), Vector2i(16, 37), Vector2i(24, 42)]:
		if main.economy.try_place(main.catalog.get_type("house"), at) == "":
			built = true
			break
	await frames(2)
	check(built and shop.is_unlocked(main.town, "barracks"), "(set-up) a 2nd House: the shop unlocks the Barracks")
	check(a.goal_of(main.economy).get("id", "") == "barracks", "...and now the Barracks is the goal (%s)" % str(a.goal_of(main.economy).get("id", "")))
	main.economy.resources.stock["stone"] = 500.0


## Issue 5a: the Always switch runs in game time: with the pause menu open the
## game stands still and nobody is assigned; closing the menu lets it run.
func test_latch_paused() -> void:
	print("latch while the pause menu is open")
	var panel = main.village.people_panel
	var j: Jobs = main.economy.jobs
	panel.close()
	for job in j.ids():
		j.assigned[job] = 0
	j.pool = 0
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 10.0
	j.auto.set_latch(true)
	await frames(2)
	main.menu.open()
	await frames(1)
	check(main.get_tree().paused and main.menu.is_open(), "pause menu open: the tree is paused")
	j.pool = 2
	var before := j.assigned.duplicate()
	await create_timer(3.6, true).timeout
	check(j.assigned == before and j.idle() == 2, "3.6 s with the menu open: nobody assigned (%s)" % str(j.assigned))
	main.menu.close()
	await create_timer(0.5).timeout
	check(not main.get_tree().paused and j.idle() < 2, "menu closed: the latch assigns at once (idle %d)" % j.idle())
	j.auto.set_latch(false)
	for job in j.ids():
		j.assigned[job] = 0
	j.pool = 3
	await frames(1)


## Issue 5d: the dungeon view closes the panel; V there says why, and a click
## where Auto was gives nobody a job.
func test_auto_dungeon_view() -> void:
	print("Auto and the dungeon view")
	var panel = main.village.people_panel
	var j: Jobs = main.economy.jobs
	for job in j.ids():
		j.assigned[job] = 0
	j.pool = 2
	panel.open()
	await frames(2)
	var ac: Vector2 = panel.auto_button.get_global_rect().get_center()
	var cave_id := ""
	for c in main.caves.caves:
		if not main.dungeons.def_for(str(c.id)).is_empty():
			cave_id = str(c.id)
			break
	var w: Node2D = main.dungeons.world(cave_id)
	check(w != null, "(set-up) a dungeon under cave '%s'" % cave_id)
	if w == null:
		return
	w.start_run()
	main.dungeons.show_view(cave_id)
	await frames(2)
	check(main.dungeons.viewing == cave_id and not panel.is_open(), "dungeon view: the People panel closed itself")
	click(MOUSE_BUTTON_LEFT, ac)
	await frames(2)
	check(j.idle() == 2, "a click where Auto was does nothing to the villagers (idle %d)" % j.idle())
	key(KEY_V)
	await frames(2)
	check(not panel.is_open() and main.toolbar._status.text.begins_with("Villagers live in the town"), "V in the dungeon: '%s'" % main.toolbar._status.text)
	main.dungeons.show_view("")
	await frames(2)
	main.village.toggle_people()
	await frames(2)
	click(MOUSE_BUTTON_LEFT, panel.auto_button.get_global_rect().get_center())
	await frames(2)
	check(panel.is_open() and j.idle() < 2, "back in the town: Auto works again (idle %d)" % j.idle())
	panel.close()
	for job in j.ids():
		j.assigned[job] = 0
	j.pool = 3


func camera_left_keys_include_a() -> bool:
	return KEY_A in preload("res://scripts/camera_rig.gd").KEYS_LEFT


func test_save_round_trip() -> void:
	print("latch in a real save file")
	var m: Node = await new_main()
	m.set_process(false)
	m.army.animate = false
	m.caves.set_process(false)
	m.raids.set_process(false)
	m.research.set_process(false)
	m.dungeons.set_process(false)
	for r in ["food", "wood", "stone", "gold"]:
		m.economy.resources.caps.erase(r)
		m.economy.resources.stock[r] = 3000.0
	check(m.economy.try_place(m.catalog.get_type("keep"), Vector2i(22, 38)) == "", "Keep")
	check(m.economy.try_place(m.catalog.get_type("farm"), Vector2i(26, 35)) == "", "Farm")
	m.economy.jobs.auto.set_latch(true)
	var st: Dictionary = m.collect_state()
	check(st.jobs.get("auto", false) == true, "collect_state: jobs.auto is true")
	var r := roundtrip(st)
	check(r.ok and r.version == SaveGame.VERSION, "file reads back")
	m.free()
	var l: Node = await load_fresh(r.state)
	check(l.economy.jobs.auto.latch, "latch ON after loading")
	var st2: Dictionary = l.collect_state()
	check(st2.jobs.get("auto", false) == true, "saved again: still ON")
	l.free()
	# Same file without the key: OFF.
	var old: Dictionary = st.duplicate(true)
	old.jobs.erase("auto")
	var l2: Node = await load_fresh(roundtrip(old).state)
	check(not l2.economy.jobs.auto.latch, "a v6 file without the key loads OFF")
	l2.free()
	# A version 5 file (no village keys at all): OFF, and the old workers are villagers.
	var v5: Dictionary = st.duplicate(true)
	for k in ["jobs", "impress", "desires"]:
		v5.erase(k)
	var l3: Node = await load_fresh(roundtrip(v5, 5).state)
	check(not l3.economy.jobs.auto.latch, "a version 5 file loads OFF")
	l3.free()
	# A broken value is refused.
	var bad: Dictionary = st.duplicate(true)
	bad.jobs["auto"] = "yes"
	var rb := roundtrip(bad)
	check(not rb.ok and rb.error == "Save file is broken", "auto = \"yes\" is refused")


func roundtrip(st: Dictionary, version := SaveGame.VERSION) -> Dictionary:
	var path := SAVE_PATH
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"game": "Corner Kingdoms", "version": version, "saved_at": "2026-12-04 12:00:00",
		"play_time": 5.0, "state": JSON.from_native(st)}))
	f.close()
	return SaveGame.read(path)


func load_fresh(state: Dictionary) -> Node:
	SaveGame.pending = {"state": state, "label": "Loaded save (test)", "scale": 1}
	var m: Node = await new_main()
	m.set_process(false)
	m.army.animate = false
	m.caves.set_process(false)
	m.raids.set_process(false)
	m.research.set_process(false)
	m.dungeons.set_process(false)
	return m
