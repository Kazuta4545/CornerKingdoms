extends "res://tests/test_base.gd"
## Impressiveness (scripts/impress.gd), headless:
##   godot --headless --path . -s res://tests/test_impress.gd
## The number (standing per building type, repeats, variety, Monument), events
## and witnesses, grace + decay, happy villagers, levels and their effects
## (villager cap, newcomer speed, welcome, influence radius, the Monument lock),
## the HUD meter, and that nothing exists without village mode.

const PATH := "user://test_impress.cfg"
const Village := preload("res://scripts/village.gd")
const CatalogScript := preload("res://scripts/building_catalog.gd")
const GridModelScript := preload("res://scripts/grid_model.gd")
const EconomyScript := preload("res://scripts/economy.gd")

var cat: BuildingCatalog
var main: Node


func near(a: float, b: float, tol := 0.001) -> bool:
	return absf(a - b) <= tol


func t(id: String) -> Dictionary:
	return cat.get_type(id)


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_achievements.json"))
	Village.forced = 0
	cat = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	check(cat.get_type("monument").is_empty(), "village mode off: the Monument is not in the catalog")
	var off: Node = await new_main()
	check(off.town.impress == null and not off.economy.impress_lock.is_valid(), "village mode off: no impressiveness")
	off.free()
	Village.forced = 1
	cat = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	test_data()
	test_standing()
	test_events_and_decay()
	test_levels_and_effects()
	main = await new_main()
	await _test_game_events()
	await _test_monument()
	await _test_hud()
	main.free()
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("impressiveness tests")


func model_and_impress() -> Array:
	var m := GridModelScript.new(cat.grid_size.x, cat.grid_size.y)
	return [m, Impress.new(m, cat)]


func put(m: GridModel, id: String, at: Vector2i) -> void:
	m.place(id, at, t(id).size)


func test_data() -> void:
	print("data")
	var mi := model_and_impress()
	var im: Impress = mi[1]
	check(im.levels.size() >= 4, "at least four levels")
	var ascending := true
	for i in range(1, im.levels.size()):
		if float(im.levels[i].at) <= float(im.levels[i - 1].at):
			ascending = false
	check(ascending and float(im.levels[0].at) == 0.0, "level thresholds go up from 0")
	check(not t("monument").is_empty() and t("monument").size == Vector2i(3, 3) and t("monument").get("unique", false),
		"Monument: 3x3, one per town")
	check(float(t("monument").impress) >= 20.0, "the Monument is worth far more than any normal building")
	check(int(t("monument").needs_impress) == 2, "the Monument needs level 2")
	var bigger := float(t("manor").impress) > float(t("house").impress) and float(t("research").impress) > float(t("farm").impress)
	check(bigger, "grander buildings are worth more (Manor > House, Research > Farm)")
	check(float(t("road").impress) < float(t("house").impress) and float(t("pond").impress) > 0.0, "decorations count a little")
	for type in cat.types + cat.extra_types:
		check(type.has("impress"), "%s has an impress value" % type.id)


func test_standing() -> void:
	print("standing: what stands")
	var mi := model_and_impress()
	var m: GridModel = mi[0]
	var im: Impress = mi[1]
	check(near(im.standing(), 0.0), "empty map: 0")
	put(m, "keep", Vector2i(10, 10))
	var keep := float(t("keep").impress)
	var variety := float(im.cfg.variety)
	check(near(im.standing(), keep + variety), "Keep: its value + 1 variety (%.2f)" % im.standing())
	check(im.welcome(), "a Keep alone is enough to be welcome")
	put(m, "house", Vector2i(2, 2))
	var h := float(t("house").impress)
	check(near(im.standing(), keep + variety + h + variety), "a House adds its value and a new type")
	put(m, "house", Vector2i(6, 2))
	var rep := float(im.cfg.repeat)
	check(near(im.standing(), keep + variety + h + h * rep + variety), "the second House counts x%.1f, no new variety" % rep)
	put(m, "house", Vector2i(10, 2))
	check(near(im.standing(), keep + variety + h * (1.0 + rep + rep * rep) + variety), "the third counts x%.2f" % (rep * rep))
	var before := im.standing()
	for x in range(20, 30):
		put(m, "road", Vector2i(x, 20))
	check(im.standing() > before and im.standing() - before < 0.6, "ten Roads add well under one point (%.2f)" % (im.standing() - before))
	check(near(im.standing() - before, float(t("road").impress) * (1.0 - pow(rep, 10)) / (1.0 - rep)), "roads follow the repeat rule and give no variety")
	before = im.standing()
	put(m, "monument", Vector2i(30, 30))
	check(near(im.standing() - before, float(t("monument").impress) + variety), "the Monument adds its 25 and a variety point")
	m.remove_at(Vector2i(31, 31))
	check(near(im.standing(), before), "demolishing it takes its points away again")
	check(near(im.value(), im.standing()), "no bonus yet: value = standing")


func test_events_and_decay() -> void:
	print("events, witnesses, decay")
	var mi := model_and_impress()
	var im: Impress = mi[1]
	check(near(im.event("cave", 0), 0.0) and near(im.bonus, 0.0), "nobody there to see it: no points")
	var cave := float(im.cfg.events.cave)
	check(near(im.event("cave", 4), cave), "four villagers: all the points (%.1f)" % im.bonus)
	check(near(im.bonus, cave), "bonus = %.1f" % cave)
	im.bonus = 0.0
	check(near(im.event("cave", 1), cave * 0.25), "one villager: a quarter")
	im.bonus = 0.0
	check(near(im.event("camp", 9), float(im.cfg.events.camp)), "more than four witnesses do not add more")
	check(near(im.event("nothing_like_this", 4), 0.0), "unknown event: nothing")
	# Grace, then slow decay.
	im.bonus = 10.0
	im.grace = 0.0
	im.event("tech", 4)
	var after := im.bonus
	im.tick(44.0, 0, 100.0)
	check(near(im.bonus, after), "no decay inside the grace time")
	im.tick(2.0, 0, 100.0)
	check(im.bonus < after and im.bonus > after - 1.0, "then it decays slowly (%.2f -> %.2f)" % [after, im.bonus])
	var rate := float(im.cfg.decay.per_second)
	var b0 := im.bonus
	im.tick(10.0, 0, 100.0)
	check(near(b0 - im.bonus, rate * 10.0), "%.2f per second" % rate)
	im.tick(10000.0, 0, 100.0)
	check(near(im.bonus, 0.0), "never below 0")
	# Cap.
	for i in 100:
		im.event("camp", 4)
	check(im.bonus <= float(im.cfg.bonus_cap) + 0.001, "bonus is capped (%.0f)" % im.bonus)
	# Events restart the grace time.
	im.bonus = 5.0
	im.grace = 0.0
	im.event("cave", 4)
	check(near(im.grace, float(im.cfg.decay.grace)), "an event restarts the grace time")
	# Happy villagers add a trickle; unhappy ones do not.
	im = model_and_impress()[1]
	im.tick(10.0, 10, 90.0)
	check(near(im.bonus, float(im.cfg.happy.per_villager_second) * 10.0 * 10.0), "10 happy villagers: a trickle (%.2f)" % im.bonus)
	im = model_and_impress()[1]
	im.tick(10.0, 10, 40.0)
	check(near(im.bonus, 0.0), "unhappy villagers add nothing")
	im.tick(10.0, 0, 100.0)
	check(near(im.bonus, 0.0), "nor does an empty town")


func test_levels_and_effects() -> void:
	print("levels and effects")
	var m := GridModelScript.new(cat.grid_size.x, cat.grid_size.y)
	var e: Economy = EconomyScript.new(m, cat)
	e.jobs = Jobs.new(m, cat)
	var terr := Territory.new(m, cat)
	var im := Impress.new(m, cat)
	var ups: Array = []
	im.level_changed.connect(func(l, up): ups.append([l, up]))
	im.apply(e.jobs, terr)
	check(im.level == 0 and not e.jobs.welcome, "start: level 0, newcomers not welcome yet")
	check(e.jobs.cap == int(im.levels[0].villager_cap) and e.jobs.speed == 1.0 and terr.impress_bonus == 0.0, "level 0 effects")
	im.bonus = 5.0
	im.tick(0.1, 0, 100.0)
	im.apply(e.jobs, terr)
	check(e.jobs.welcome, "value 5: welcome")
	im.bonus = float(im.levels[1].at) - 0.5
	im.tick(0.1, 0, 100.0)
	check(im.level == 0 and ups.is_empty(), "just below level 1: nothing")
	im.bonus = float(im.levels[1].at) + 1.0
	im.tick(0.1, 0, 100.0)
	im.apply(e.jobs, terr)
	check(im.level == 1 and ups == [[1, true]], "level 1 reached, one signal")
	check(e.jobs.cap == int(im.levels[1].villager_cap) and near(e.jobs.speed, float(im.levels[1].speed)), "level 1: more villagers, faster newcomers")
	im.bonus = float(im.levels[2].at) + 1.0
	im.tick(0.1, 0, 100.0)
	im.apply(e.jobs, terr)
	check(im.level == 2 and near(terr.impress_bonus, float(im.levels[2].radius)) and terr.impress_bonus > 0.0, "level 2: +%d influence" % int(terr.impress_bonus))
	im.bonus = float(im.levels[3].at) + 1.0
	im.tick(0.1, 0, 100.0)
	im.apply(e.jobs, terr)
	check(im.level == 3 and e.jobs.cap >= 1000000, "top level: no villager cap")
	check(near(e.jobs.speed, float(im.levels[3].speed)) and terr.impress_bonus == float(im.levels[3].radius), "top level speed and land")
	# Falling back: slowly, with a down signal and the effects taken back.
	im.bonus = 0.0
	im.tick(0.1, 0, 100.0)
	im.apply(e.jobs, terr)
	check(im.level == 0 and ups.back() == [0, false] and terr.impress_bonus == 0.0 and e.jobs.cap == int(im.levels[0].villager_cap), "back to level 0: effects gone")
	check(im.text().begins_with("Unknown ") and im.text().find("->") > 0, "text names the next level: %s" % im.text())
	# The level really changes how fast people come (jobs.gd uses speed and cap).
	check(im.building_lock(t("monument")) == "Needs Admired", "Monument locked at level 0: %s" % im.building_lock(t("monument")))
	im.bonus = float(im.levels[2].at) + 1.0
	im.tick(0.1, 0, 100.0)
	check(im.building_lock(t("monument")) == "", "Monument open at level 2")
	check(im.building_lock(t("house")) == "", "ordinary buildings never locked")
	# Save/load keeps the number and does not pop up a level-up.
	var s := im.save_state()
	var im2 := Impress.new(m, cat)
	var got: Array = []
	im2.level_changed.connect(func(l, up): got.append(l))
	im2.load_state(s)
	check(near(im2.bonus, im.bonus) and im2.level == im.level and got.is_empty(), "state round trip, no level-up message")


func place(type: String, at: Vector2i) -> String:
	return main.economy.try_place(main.catalog.get_type(type), at)


func _test_game_events() -> void:
	print("events in a real game")
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 5000.0
	check(place("keep", Vector2i(22, 38)) == "", "Keep placed")
	await frames(2)
	var im: Impress = main.town.impress
	check(im != null and main.economy.impress_lock.is_valid(), "village game: the city has impressiveness")
	check(near(im.bonus, 0.0), "no bonus yet")
	main.economy.jobs.pool = 6
	var before := im.bonus
	var cid: String = main.caves.caves[0].id
	clear_cave(main, cid)
	check(near(im.bonus - before, float(im.cfg.events.cave)), "clearing a cave: +%d" % int(im.cfg.events.cave))
	before = im.bonus
	main.research.complete("masonry")
	check(near(im.bonus - before, float(im.cfg.events.tech)), "a tech researched: +%d" % int(im.cfg.events.tech))
	before = im.bonus
	main.village._on_camp_won({"name": "Test Camp", "id": "x"}, {}, 0)
	check(near(im.bonus - before, float(im.cfg.events.camp)), "a camp won: +%d" % int(im.cfg.events.camp))
	before = im.bonus
	var raider: Dictionary = main.army.spawn("burrowling", Vector2i(30, 50), {"raid": main.territory.keep_id(),
		"raid_home": Vector2i(30, 50), "raid_cave": "north_burrow", "raid_state": "march", "raid_stuck": 0.0, "order": "raid"})
	main.army.kill(raider)
	check(near(im.bonus - before, float(im.cfg.events.raider)), "a raider killed: +%.1f" % float(im.cfg.events.raider))
	before = im.bonus
	var other: Dictionary = main.army.spawn("burrowling", Vector2i(31, 50))
	main.army.kill(other)
	check(near(im.bonus, before), "a plain enemy dying is not a raider")
	# Villagers' number matters: an empty town impresses nobody.
	main.economy.jobs.pool = 0
	before = im.bonus
	main.research.complete("lookouts")
	check(near(im.bonus, before), "no villagers, no witnesses, no points")
	main.economy.jobs.pool = 6
	# Standing follows the real map.
	var st := im.standing()
	check(st >= float(main.catalog.get_type("keep").impress), "standing counts the Keep (%.1f)" % st)
	place("house", Vector2i(19, 37))
	check(im.standing() > st, "a House raises the standing")
	# The level message goes through the city's news (status line).
	im.bonus = float(im.levels[1].at) + 1.0
	await frames(3)
	check(im.level >= 1, "ticking the town moves the level (%d)" % im.level)
	check(main.economy.jobs.cap == int(im.levels[im.level].villager_cap) or im.level >= 3, "the pool's villager cap follows the level")
	im.bonus = 0.0
	im.grace = 0.0
	await frames(3)


func _test_monument() -> void:
	print("the Monument")
	var im: Impress = main.town.impress
	im.bonus = 0.0
	await frames(2)
	main.territory.bonus = 60.0
	var spot := Vector2i(-1, -1)
	var mt: Dictionary = main.catalog.get_type("monument")
	for y in range(34, 50):
		for x in range(14, 34):
			var o := Vector2i(x, y)
			if spot.x < 0 and main.model.can_place(o, Vector2i(3, 3)) and main.territory.check(mt, o) == "":
				spot = o
	check(spot.x >= 0, "found a free 3x3 spot")
	check(main.economy.check_place(main.catalog.get_type("monument"), spot) == "Needs Admired", "locked below Admired: 'Needs Admired'")
	var locked: Dictionary = main.village.shop.locked_ids(main.town)
	check(locked.get("monument", "") == "Needs Admired", "the shop greys it out with the same reason")
	im.bonus = float(im.levels[2].at) + 2.0
	await frames(3)
	check(im.level == 2, "Admired reached (level %d)" % im.level)
	check(not main.village.shop.locked_ids(main.town).has("monument"), "shop: Monument open")
	var st := im.standing()
	var why_not := place("monument", spot)
	check(why_not == "", "Monument placed (%s at %s)" % [why_not, spot])
	check(near(im.standing() - st, float(main.catalog.get_type("monument").impress) + float(im.cfg.variety)), "it adds 25 + variety to the standing")
	check(near(im.bonus, float(im.levels[2].at) + 2.0 + float(im.cfg.events.wonder), 0.2), "and +%d wonder points (villagers watched it go up)" % int(im.cfg.events.wonder))
	check(main.economy.check_place(main.catalog.get_type("monument"), spot + Vector2i(4, 0)) != "", "only one Monument")
	check(main.territory.impress_bonus == float(im.levels[2].radius), "Admired: +1 influence on the land")
	# Level 0 again: the land shrinks back, the Monument stays built.
	main.model.remove_at(spot)
	im.bonus = 0.0
	im.grace = 0.0
	await frames(3)
	check(main.territory.impress_bonus == 0.0, "impressiveness gone: the extra land is gone")


func _test_hud() -> void:
	print("HUD meter")
	var im: Impress = main.town.impress
	im.bonus = 12.0
	await frames(4)
	var meter: HBoxContainer = main.village.meter
	var win := Rect2(Vector2.ZERO, Vector2(256, 256))
	check(meter != null and meter.is_visible_in_tree() and win.encloses(meter.get_global_rect()), "meter inside the window %s" % str(meter.get_global_rect()))
	check(meter.get_global_rect().end.y <= 16.0, "meter sits in the stock bar row")
	check(meter.number.text == str(floori(im.value())), "meter shows the number (%s)" % meter.number.text)
	var pop_rect: Rect2 = main.stock_label._pop.get_global_rect()
	check(meter.get_global_rect().end.x <= pop_rect.position.x + 0.5, "meter does not overlap Pop")
	check(meter.frac > 0.0 and meter.frac < 1.0, "bar partly filled toward the next level (%.2f)" % meter.frac)
	motion(Vector2(2, 2))
	motion(meter.get_global_rect().get_center())
	await frames(2)
	check(main.toolbar._status.text.begins_with("Unknown") or main.toolbar._status.text.begins_with(im.level_name()), "hover shows the level in the status line: %s" % main.toolbar._status.text)
	click_control(meter)
	await frames(2)
	check(main.village.people_panel.is_open(), "a click opens the People panel")
	var panel = main.village.people_panel
	check(panel.impress_label.text == im.text(), "panel shows the level line: %s" % panel.impress_label.text)
	var pr: Rect2 = panel.get_global_rect()
	check(win.encloses(pr) and pr.end.y <= main.toolbar.get_global_rect().position.y and pr.size.y <= 190.0, "panel with the impressiveness row still fits: %d px tall" % int(pr.size.y))
	motion(panel.impress_row.get_global_rect().get_center())
	await frames(2)
	check(panel.info.text.find("villagers") >= 0, "hover on the row explains the level: %s" % panel.info.text)
	panel.close()
