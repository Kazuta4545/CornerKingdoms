extends "res://tests/test_base.gd"
## Villager desires (scripts/desires.gd), headless:
##   godot --headless --path . -s res://tests/test_desires.gd
## One mood per job group; every desire's own test (home, food, wood, safety,
## market, rest); group weights; moods move slowly; output and leaving follow
## the mood; fulfilled wants cheer the city; save/load; the People panel shows
## what is missing; nothing exists without village mode.

const PATH := "user://test_desires.cfg"
const Village := preload("res://scripts/village.gd")
const CatalogScript := preload("res://scripts/building_catalog.gd")
const GridModelScript := preload("res://scripts/grid_model.gd")
const EconomyScript := preload("res://scripts/economy.gd")


class FakeArmy:
	extends RefCounted
	var n := 0
	func soldier_count() -> int:
		return n


class FakeRaids:
	extends RefCounted
	var list: Array = []
	func raiders() -> Array:
		return list


class FakeTown:
	extends RefCounted
	var economy: Economy
	var model: GridModel
	var army := FakeArmy.new()
	var raids := FakeRaids.new()


var cat: BuildingCatalog
var main: Node


func near(a: float, b: float, tol := 0.001) -> bool:
	return absf(a - b) <= tol


func t(id: String) -> Dictionary:
	return cat.get_type(id)


## A city: `pool` villagers, room for `room` more, Food and Wood stocked.
func town(pool: int, room: int) -> FakeTown:
	var f := FakeTown.new()
	f.model = GridModelScript.new(cat.grid_size.x, cat.grid_size.y)
	f.economy = EconomyScript.new(f.model, cat)
	f.economy.base_population = pool + room
	for r in ["food", "wood", "stone", "gold"]:
		f.economy.resources.caps.erase(r)
		f.economy.resources.stock[r] = 80.0 if r in ["food", "wood"] else 500.0
	f.economy.jobs = Jobs.new(f.model, cat)
	f.economy.jobs.founded = true
	f.economy.jobs.pool = pool
	return f


func new_desires(f: FakeTown) -> Desires:
	return Desires.new(f.economy.jobs.groups())


func set_food(f: FakeTown, x: float) -> void:
	f.economy.resources.stock["food"] = x


func put(f: FakeTown, id: String, at: Vector2i) -> void:
	if f.economy.try_place(t(id), at) != "":
		check(false, "put %s at %s: %s" % [id, at, f.economy.try_place(t(id), at)])


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_achievements.json"))
	Village.forced = 0
	var off: Node = await new_main()
	check(off.town.desires == null, "village mode off: no desires")
	off.free()
	Village.forced = 1
	cat = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	test_data()
	test_mood_math()
	test_each_desire()
	test_safety_window()
	test_group_weights()
	test_moods_move_slowly()
	test_output_and_production()
	test_leaving()
	test_cheer()
	test_save()
	main = await new_main()
	await _test_town_and_panel()
	main.free()
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("desires tests")


func test_data() -> void:
	print("data")
	var f := town(4, 4)
	var d := new_desires(f)
	check(d.defs.size() == 6, "six desires (%d)" % d.defs.size())
	for id in ["shelter", "food", "wood", "safety", "market", "rest"]:
		check(not d.def_of(id).is_empty(), "desire '%s' is defined" % id)
		var ic := str(d.def_of(id).icon)
		check(ResourceLoader.exists("res://assets/sprites/ui/%s.png" % ic) or ResourceLoader.exists("res://assets/sprites/icons/%s.png" % ic),
			"desire '%s': icon '%s' exists" % [id, ic])
		check(str(d.def_of(id).hint) != "" and str(d.def_of(id).name) != "", "desire '%s' has a name and a hint" % id)
	# Six since stage C2: the builder is a job group too (it has a mood like any).
	check(d.group_ids.size() == 6 and d.group_ids.has("idle") and d.group_ids.has("builder"),
		"a mood for every job group and Idle (%s)" % str(d.group_ids))
	for g in d.group_ids:
		check(near(d.mood[g], 100.0), "%s starts content (100)" % g)
	check(near(d.weight("farmer", "food"), 40.0) and near(d.weight("farmer", "rest"), 15.0), "farmers: food 40, rest 10 x 1.5")
	check(near(d.weight("woodcutter", "wood"), 0.0), "woodcutters do not care about firewood")
	check(near(d.weight("miner", "safety"), 30.0), "miners care more about safety (20 x 1.5)")
	check(near(d.weight("trader", "market"), 20.0), "traders want a Market twice as much")
	check(near(d.weight("idle", "food"), 40.0), "idle villagers want food too")


func test_mood_math() -> void:
	print("mood and output math")
	var f := town(8, 4)
	var d := new_desires(f)
	check(near(d.target("farmer"), 100.0), "nothing active: target 100")
	d.active = {"shelter": true, "food": true, "wood": true, "safety": true, "market": true, "rest": true}
	d.met = {"shelter": false, "food": false, "wood": false, "safety": false, "market": false, "rest": false}
	check(near(d.target("farmer"), 0.0), "all unmet: target never below 0")
	d.met["food"] = true
	check(near(d.target("idle"), 100.0 - 30 - 10 - 20 - 10 - 10), "food met: idle target 20 (%s)" % d.target("idle"))
	d.met = {"shelter": true, "food": false, "wood": true, "safety": true, "market": true, "rest": true}
	check(near(d.target("idle"), 60.0), "only food unmet: 100 - 40")
	d.active["food"] = false
	check(near(d.target("idle"), 100.0), "an inactive desire does not count")
	check(near(d.output_mult(100.0), 1.0) and near(d.output_mult(60.0), 1.0), "mood 60 and up: full output")
	check(near(d.output_mult(30.0), 0.75), "mood 30: 75% output")
	check(near(d.output_mult(0.0), 0.5), "mood 0: half output, never zero")
	check(d.output_mult(59.0) < 1.0 and d.output_mult(59.0) > d.output_mult(58.0), "below 60: output falls with the mood")
	check(near(d.worst_mood(), 100.0), "worst mood 100 when all content")
	d.mood["miner"] = 33.0
	check(near(d.worst_mood(), 33.0), "worst mood = lowest group")
	check(near(d.worst_mood(f.economy.jobs), 100.0), "empty groups do not count for the worst mood")
	f.economy.jobs.pool = 8
	f.economy.jobs.set_count("miner", 0)
	check(near(d.worst_mood(f.economy.jobs), 100.0), "a group with nobody in it never raises the alarm")


func evaluate(f: FakeTown) -> Desires:
	var d := new_desires(f)
	d.evaluate(f)
	return d


func test_each_desire() -> void:
	print("each desire")
	# shelter
	var f := town(4, 0)
	var d := evaluate(f)
	check(d.met.shelter, "shelter: pool fits the room -> met")
	f.economy.base_population = 3
	d.evaluate(f)
	check(not d.met.shelter and d.active.shelter, "shelter: more people than places -> unmet")
	f.economy.base_population = 4
	d.evaluate(f)
	check(d.met.shelter, "shelter: back to met")
	# food
	f = town(4, 4)
	d = evaluate(f)
	check(d.met.food, "food: 80 in the stockpile -> met")
	set_food(f, 4.0)
	d.evaluate(f)
	check(not d.met.food, "food: under 5 -> unmet")
	set_food(f, 5.0)
	d.evaluate(f)
	check(d.met.food, "food: exactly 5 -> met")
	set_food(f, 0.0)
	d.evaluate(f)
	check(not d.met.food, "food: 0 (hungry) -> unmet")
	# wood
	f = town(4, 4)
	d = evaluate(f)
	check(d.met.wood, "wood: 80 -> met")
	f.economy.resources.stock["wood"] = 4.0
	d.evaluate(f)
	check(not d.met.wood, "wood: under 5 -> unmet")
	# market (needs 3 villagers to matter)
	f = town(3, 4)
	d = evaluate(f)
	check(d.active.market and not d.met.market, "market: 3 villagers and no Market -> unmet")
	put(f, "market", Vector2i(10, 10))
	d.evaluate(f)
	check(d.met.market, "market: a Market stands -> met")
	f = town(2, 4)
	d = evaluate(f)
	check(not d.active.market and d.met.market, "market: not wanted below 3 villagers")
	# rest: a Pond for every 8 villagers, from 4 villagers
	f = town(3, 20)
	d = evaluate(f)
	check(not d.active.rest, "rest: not wanted below 4 villagers")
	f.economy.jobs.pool = 5
	d.evaluate(f)
	check(d.active.rest and not d.met.rest, "rest: 5 villagers, no Pond -> unmet")
	put(f, "pond", Vector2i(12, 12))
	d.evaluate(f)
	check(d.met.rest, "rest: one Pond rests up to 8")
	f.economy.jobs.pool = 9
	d.evaluate(f)
	check(not d.met.rest, "rest: 9 villagers need a second Pond")
	put(f, "pond", Vector2i(16, 12))
	d.evaluate(f)
	check(d.met.rest, "rest: two Ponds rest 16")
	# safety is covered in test_safety_window


func test_safety_window() -> void:
	print("safety")
	var f := town(2, 4)   # (2 villagers: no Market or Pond wanted yet)
	var d := new_desires(f)
	d.tick(f, 0.5)
	check(not d.active.safety and d.met.safety, "no raid yet: safety is not wanted")
	check(near(d.target("miner"), 100.0), "no raid yet: miners are content")
	f.raids.list = [{"raid": true}]
	d.tick(f, 0.5)
	check(d.active.safety and not d.met.safety, "raiders about, no soldiers, no tower, no walls -> unmet")
	check(near(d.target("miner"), 70.0) and near(d.target("farmer"), 80.0), "miners lose 30, farmers 20")
	f.army.n = 1
	d.tick(f, 0.5)
	check(not d.met.safety, "one soldier is not enough")
	f.army.n = 2
	d.evaluate(f)
	check(d.met.safety, "two soldiers -> safe")
	f.army.n = 0
	put(f, "watchtower", Vector2i(10, 10))
	d.evaluate(f)
	check(d.met.safety, "a Watchtower -> safe")
	f = town(2, 4)
	d = new_desires(f)
	f.raids.list = [{"raid": true}]
	d.tick(f, 0.5)
	for i in 7:
		put(f, "wall", Vector2i(2 + i, 2))
	d.evaluate(f)
	check(not d.met.safety, "7 wall pieces: not enough")
	put(f, "wall", Vector2i(9, 2))
	d.evaluate(f)
	check(d.met.safety, "8 wall pieces -> safe")
	# The want lasts 90 s after the last raider is gone.
	f = town(2, 4)
	d = new_desires(f)
	f.raids.list = [{"raid": true}]
	d.tick(f, 0.5)
	f.raids.list = []
	for i in 170:
		d.tick(f, 0.5)
	check(d.active.safety, "85 s after the raid: still wanted")
	for i in 20:
		d.tick(f, 0.5)
	check(not d.active.safety, "95 s after the raid: the want is over")


func test_group_weights() -> void:
	print("group weights")
	var f := town(2, 4)
	var d := new_desires(f)
	put(f, "market", Vector2i(10, 10))   # (before the Wood runs out)
	f.economy.resources.stock["wood"] = 0.0
	d.tick(f, 0.5)
	check(not d.met.wood, "wood unmet")
	check(d.unmet("woodcutter").is_empty() and near(d.target("woodcutter"), 100.0), "woodcutters ignore it")
	check(d.unmet("farmer") == ["wood"] and near(d.target("farmer"), 90.0), "farmers lose 10")
	f.economy.jobs.pool = 5
	d.tick(f, 0.5)
	check(d.unmet("farmer").has("rest") and near(d.weight("farmer", "rest"), 15.0), "farmers also want rest from 4 villagers")
	check(not d.unmet("miner").has("rest") or near(d.weight("miner", "rest"), 10.0), "miners' rest weight is the plain 10")
	check(near(d.target("farmer"), 100.0 - 10.0 - 15.0), "farmer target = 100 - wood 10 - rest 15 (%s)" % d.target("farmer"))
	# All wants unmet: reachable below the leaving line (15) for a farmer.
	set_food(f, 0.0)
	f.economy.base_population = 1
	f.raids.list = [{"raid": true}]
	d.tick(f, 0.5)
	check(d.target("farmer") < 15.0, "every want unmet pushes a farmer under the leaving line (%s)" % d.target("farmer"))
	check(d.unmet("farmer").has("wood") and not d.unmet("woodcutter").has("wood"), "woodcutters still ignore the missing firewood")


func test_moods_move_slowly() -> void:
	print("moods move slowly")
	var f := town(2, 4)
	var d := new_desires(f)
	set_food(f, 0.0)
	d.tick(f, 0.1)
	check(d.mood.idle > 99.0, "mood does not jump: %s after 0.1 s" % d.mood.idle)
	for i in 100:
		d.tick(f, 0.1)
	check(near(d.mood.idle, 100.0 - 1.5 * 10.1, 0.5), "1.5 points per second (%s after 10 s)" % d.mood.idle)
	for i in 600:
		d.tick(f, 0.1)
	check(near(d.mood.idle, 60.0, 0.01), "settles at the target 60 (%s)" % d.mood.idle)
	set_food(f, 60.0)
	for i in 100:
		d.tick(f, 0.1)
	check(d.mood.idle > 60.0 and d.mood.idle < 100.0, "meeting the want brings the mood back slowly (%s)" % d.mood.idle)
	for i in 400:
		d.tick(f, 0.1)
	check(near(d.mood.idle, 100.0), "and fully in the end")


func test_output_and_production() -> void:
	print("output follows mood")
	var f := town(4, 6)
	put(f, "farm", Vector2i(4, 4))
	f.economy.jobs.set_count("farmer", 1)
	var full := float(f.economy.production_rates().get("food", 0.0))
	check(full > 0.0, "a farmer makes Food (%s)" % full)
	var d := new_desires(f)
	for i in 50:
		d.tick(f, 0.1)
	check(near(float(f.economy.production_rates().get("food", 0.0)), full), "content villagers: exactly the old output")
	d.mood["farmer"] = 30.0
	d.tick(f, 0.1)
	var low := float(f.economy.production_rates().get("food", 0.0))
	check(near(low, full * d.output_mult(d.mood.farmer), 0.001) and low < full, "unhappy farmer: output x %s" % snappedf(low / full, 0.01))
	d.mood["farmer"] = 0.0
	d.tick(f, 0.1)
	var zero := float(f.economy.production_rates().get("food", 0.0))
	check(zero > full * 0.45 and zero < full * 0.55, "at mood 0 a farmer still makes about half (%s)" % snappedf(zero / full, 0.01))
	check(near(f.economy.jobs.mult.farmer, d.output_mult(d.mood.farmer)), "jobs.mult carries it")
	# Another group's mood does not touch the farmer.
	d.mood["farmer"] = 100.0
	d.mood["miner"] = 0.0
	d.tick(f, 0.1)
	check(near(float(f.economy.production_rates().get("food", 0.0)), full), "an unhappy miner leaves the farmer's output alone")


func test_leaving() -> void:
	print("unhappy groups leave")
	var f := town(4, 6)
	var j: Jobs = f.economy.jobs
	j.welcome = false
	var left: Array = []
	j.left.connect(func(why): left.append(why))
	var d := new_desires(f)
	# Firewood matters so much (weight 100, test-only) that a missing stock sinks everybody.
	d.def_of("wood")["weight"] = 100.0
	for i in 1500:   # 150 s
		d.tick(f, 0.1)
		f.economy.resources.stock["wood"] = 0.0
		set_food(f, 200.0)
		f.economy.tick(0.1)
	check(near(d.mood.idle, 0.0, 0.01), "idle mood sank to its target 0 (%s)" % d.mood.idle)
	check(left == ["unhappy", "unhappy"] and j.pool == 2, "two villagers left, slowly, as 'unhappy' (%s, pool %d)" % [str(left), j.pool])
	# Wood comes back: the mood recovers and nobody else leaves.
	for i in 1500:
		d.tick(f, 0.1)
		f.economy.resources.stock["wood"] = 50.0
		set_food(f, 200.0)
		f.economy.tick(0.1)
	check(j.pool == 2 and d.mood.idle > 90.0, "wants met: mood back up (%s), the rest stay (pool %d)" % [snappedf(d.mood.idle, 0.1), j.pool])


func test_cheer() -> void:
	print("fulfilled wants cheer the city")
	var f := town(4, 4)
	var d := new_desires(f)
	var got: Array = []
	d.fulfilled.connect(func(id): got.append(id))
	set_food(f, 0.0)
	for i in 80:   # 40 s unmet
		d.tick(f, 0.5)
	set_food(f, 60.0)
	d.tick(f, 0.5)
	check(got == ["food"], "food unmet for 40 s, then met: 'fulfilled' fires once (%s)" % str(got))
	d.tick(f, 0.5)
	check(got.size() == 1, "and not again while it stays met")
	got.clear()
	set_food(f, 0.0)
	for i in 10:   # 5 s only
		d.tick(f, 0.5)
	set_food(f, 60.0)
	d.tick(f, 0.5)
	check(got.is_empty(), "a short dip (5 s) is no feat: no cheer")
	# Not active (safety) never cheers.
	f.raids.list = [{"raid": true}]
	for i in 60:
		d.tick(f, 0.5)
	f.army.n = 2
	d.tick(f, 0.5)
	check(got == ["safety"], "safety unmet 30 s, then 2 soldiers: cheer for safety (%s)" % str(got))


func test_save() -> void:
	print("save / load")
	var f := town(4, 4)
	var d := new_desires(f)
	d.mood["farmer"] = 41.5
	d.mood["idle"] = 7.0
	d.raid_left = 33.0
	var s := d.save_state()
	var round_trip = JSON.parse_string(JSON.stringify(s))
	var d2 := new_desires(f)
	d2.load_state(round_trip)
	check(near(d2.mood.farmer, 41.5) and near(d2.mood.idle, 7.0) and near(d2.mood.miner, 100.0), "moods survive a JSON round trip, missing groups are 100")
	check(near(d2.raid_left, 33.0), "raid window survives")
	d2.load_state({})
	check(near(d2.mood.farmer, 100.0) and near(d2.raid_left, 0.0), "an empty state means content, no raid")
	d2.load_state({"mood": {"farmer": 500.0, "idle": -4.0, "bogus": 3.0}, "raid_left": -9.0})
	check(near(d2.mood.farmer, 100.0) and near(d2.mood.idle, 0.0) and not d2.mood.has("bogus") and near(d2.raid_left, 0.0), "values are clamped, unknown groups ignored")


func place(type: String, at: Vector2i) -> int:
	var why: String = main.economy.try_place(main.catalog.get_type(type), at)
	if why != "":
		print("  place %s at %s: %s" % [type, at, why])
	return main.model.building_at(at)


func _test_town_and_panel() -> void:
	print("town + People panel")
	var tw = main.town
	check(tw.desires != null, "village mode on: the town has desires")
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 5000.0
	place("keep", Vector2i(22, 38))
	place("house", Vector2i(19, 37))
	place("farm", Vector2i(26, 35))
	await frames(2)
	var j: Jobs = main.economy.jobs
	j.set_count("farmer", 1)
	check(tw.desires.group_ids == j.groups(), "one mood per job group")
	await create_timer(1.0).timeout
	check(tw.desires.worst_mood() >= 99.0, "everything provided: villagers are content")
	var panel = main.village.people_panel
	panel.open()
	await frames(3)
	var shown := 0
	for g in panel.rows:
		shown += panel.rows[g].want_box.get_child_count()
	check(shown == 0, "content villagers: no desire icons")
	check(main.hud.people_button.text.find("!") < 0, "no '!' on the People button")
	# Run out of wood and food.
	main.economy.resources.stock["wood"] = 0.0
	main.economy.resources.stock["food"] = 0.0
	main.economy.resources.caps["food"] = 0.0
	await create_timer(1.2).timeout
	await frames(2)
	check(panel.rows["farmer"].want_box.get_child_count() == 2 or panel.rows["farmer"].want_box.get_child_count() >= 1,
		"farmer row shows icons for what is missing (%d)" % panel.rows["farmer"].want_box.get_child_count())
	check(panel.rows["woodcutter"].want_box.get_child_count() == panel.rows["farmer"].want_box.get_child_count() - 1,
		"woodcutters show one icon less than farmers: they do not care about wood")
	var win := Rect2(Vector2.ZERO, Vector2(256, 256))
	var pr: Rect2 = panel.get_global_rect()
	check(win.encloses(pr) and pr.end.y <= main.toolbar.get_global_rect().position.y and pr.size.y <= 190.0,
		"panel with icons still fits above the toolbar (%d px tall)" % int(pr.size.y))
	var fr: Control = panel.rows["farmer"].row
	check(win.encloses(fr.get_global_rect()), "icons stay inside the row")
	motion(fr.get_global_rect().get_center() + Vector2(-30, 0))
	await frames(2)
	check(panel.info.text.begins_with("Farmers want"), "hovering the Farmer row says what they want: %s" % panel.info.text)
	check(panel.info.text.find("mood") > 0, "...and the mood")
	# Let the mood sink: the name changes colour, the button gets a '!'.
	await create_timer(0.2).timeout
	tw.desires.mood["farmer"] = 20.0
	tw.desires.mood["idle"] = 20.0
	await frames(3)
	check(main.hud.people_button.text.begins_with("!"), "unhappy villagers: '!' on the People button (%s)" % main.hud.people_button.text)
	check(panel.rows["farmer"].name.get_theme_color("font_color") == panel.COL_BAD, "an unhappy group's name turns red")
	# A fulfilled want adds impressiveness (scaled by the witnesses).
	var before: float = tw.impress.bonus
	tw.desires.fulfilled.emit("food")
	check(tw.impress.bonus > before and is_equal_approx(tw.impress.bonus - before, 1.0 * tw.impress.witness_factor(j.pool)),
		"a fulfilled want gives impressiveness (+%s)" % snappedf(tw.impress.bonus - before, 0.01))
	# Fix it.
	main.economy.resources.stock["wood"] = 100.0
	main.economy.resources.stock["food"] = 100.0
	main.economy.resources.caps.erase("food")
	await create_timer(1.0).timeout
	await frames(2)
	check(panel.rows["farmer"].want_box.get_child_count() == 0, "icons go away when the wants are met")
	panel.close()
