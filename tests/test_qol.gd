extends "res://tests/test_base.gd"
## Polish D4b QoL changes (Jamie's picks, 2026-12-14): one section per item.
##   1. raid news wins the status line; soldiers-ready waits behind it
##   2. minimap frame blinks red while raiders are in the town (dungeon too)
##   3. low-Food amber on the stock bar under 60 s at the net rate
##   4. unaffordable cost parts in red (hover box, phone info, Research rows)
##   7. the training queue on the flag ("3/10") and in the click message
##   godot --headless --path . -s res://tests/test_qol.gd

const PATH := "user://test_qol.cfg"
const Village := preload("res://scripts/village.gd")
const UiAnim := preload("res://scripts/ui_anim.gd")

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Village.forced = 0
	await _fresh_main()
	_test_message_priority()
	main.queue_free()
	await frames(2)
	await _test_minimap_raid_frame()
	await _test_low_food_amber()
	await _test_unaffordable_red()
	await _test_training_queue_flag()
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("qol tests")


## A fresh game with the clocks stopped so each section steps what it needs.
func _fresh_main() -> void:
	main = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.view.animate = false
	main.toolbar.deselect()


# --- 1. Raid news wins the status line ----------------------------------------------

func _test_message_priority() -> void:
	print("1. raid news wins the status line")
	var tiles: Array = main.army.free_tiles_near(Vector2i(24, 40), 6, [], null, 300, true)
	var units: Array = []
	for i in mini(4, tiles.size()):
		units.append(main.army.spawn("melee", tiles[i]))
	check(units.size() == 4, "4 real soldiers to train-test the message path (%d)" % units.size())
	var raid := "Ironjaw Clan sends 8 raiders toward House"
	main.raids._say(raid, main.NEWS_SECONDS)
	check(main.toolbar.status_text() == raid, "raid news is on the status line (%s)" % main.toolbar.status_text())
	main._on_trained(0, units.slice(0, 2), -1)
	check(main.toolbar.status_text() == raid,
		"a '2 soldiers ready' message waits behind raid news (%s)" % main.toolbar.status_text())
	main._on_trained(0, units.slice(0, 4), -1)
	check(main.toolbar.status_text() == raid,
		"a '4 soldiers ready' message waits too (%s)" % main.toolbar.status_text())
	for i in 52:
		main._process(0.1)
	check(main.toolbar.status_text() == "4 soldiers ready",
		"when the news ends only the latest count shows (%s)" % main.toolbar.status_text())
	for i in 21:
		main._process(0.1)
	check(main.toolbar.status_text() != "4 soldiers ready",
		"the soldiers-ready line ends after its own time (%s)" % main.toolbar.status_text())
	main.raids._say("Raid one", main.NEWS_SECONDS)
	main.raids._say("Raid two", main.NEWS_SECONDS)
	check(main.toolbar.status_text() == "Raid two",
		"a new important message replaces an older one (%s)" % main.toolbar.status_text())
	main._on_trained(0, units.slice(0, 1), -1)
	check(main.toolbar.status_text() == "Raid two",
		"and soldiers-ready still waits behind it (%s)" % main.toolbar.status_text())
	# Playtest 2026-12-19: one recruit said "1 soldiers ready".
	for i in 52:
		main._process(0.1)
	check(main.toolbar.status_text() == "1 soldier ready",
		"one recruit: '1 soldier ready', singular (%s)" % main.toolbar.status_text())


# --- 2. Minimap frame red while raiders are in the town ------------------------------

## The minimap's red-frame state at `ms` (false on an old tree without the method).
func _raid_frame(mm: Control, ms: int) -> bool:
	if not mm.has_method("raid_frame_on"):
		return false
	return bool(mm.raid_frame_on(ms))


func _raid_frame_color(mm: Control) -> Color:
	if not mm.has_method("raid_frame_color"):
		return Color.TRANSPARENT
	return mm.raid_frame_color()


func _test_minimap_raid_frame() -> void:
	print("2. minimap frame red while raiders are in the town")
	await _fresh_main()
	check(main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 38)) == "", "Keep placed")
	var mm: Control = main.hud.minimap
	check(not _raid_frame(mm, 0), "no raider: the frame is not red")
	var spawned: Array = main.raids.spawn({"cave": "hollow", "left": 0.0, "level": 1, "kinds": ["skeleton"],
		"name": "Hollow Crypt", "noun": "skeletons"})
	check(spawned.size() == 1 and not main.raids.raiders().is_empty(),
		"a raider is in the town (%d spawned)" % spawned.size())
	check(_raid_frame(mm, 0), "raider in town: the frame is red on the on phase")
	check(not _raid_frame(mm, 250), "and blinks off at the next phase")
	var col := _raid_frame_color(mm)
	check(col == mm.C_WARN and col.r > col.g and col.r > col.b,
		"the red is D2's raid warning red (%s)" % str(col))
	Look.reduce_motion = true
	check(_raid_frame(mm, 0) and _raid_frame(mm, 250), "Reduce motion: the frame is steady red")
	Look.reset()
	main.dungeons.world("hollow")
	main.dungeons.show_view("hollow")
	check(main.dungeons.viewing == "hollow" and mm.px_per_tile == 2,
		"dungeon in view (minimap shows the dungeon: %s, %d)" % [main.dungeons.viewing, mm.px_per_tile])
	check(_raid_frame(mm, 0), "dungeon in view: the frame is still red for the town's raiders")
	Look.reduce_motion = true
	check(_raid_frame(mm, 250), "Reduce motion in the dungeon: steady red too")
	Look.reset()
	main.dungeons.show_view("")
	for u in main.raids.raiders().duplicate():
		main.army.kill(u)
	check(main.raids.raiders().is_empty(), "the raid is over")
	check(not _raid_frame(mm, 0) and not _raid_frame(mm, 250), "raid over: the frame is back to normal")
	main.queue_free()
	await frames(2)


# --- 3. Low-Food amber on the stock bar -----------------------------------------------

func _test_low_food_amber() -> void:
	print("3. Food turns amber when under a minute is left")
	await _fresh_main()
	var eco: Economy = main.economy
	var sb = main.stock_label
	main.territory.bonus = 99.0   # free placement; the economy's own numbers decide the colour
	for r in eco.resources.ids:
		eco.resources.caps.erase(r)
		eco.resources.stock[r] = 5000.0
	check(eco.try_place(main.catalog.get_type("keep"), Vector2i(22, 38)) == "", "Keep placed")
	check(eco.try_place(main.catalog.get_type("house"), Vector2i(26, 38)) == "", "House placed")
	check(eco.try_place(main.catalog.get_type("quarry"), Vector2i(18, 40)) == "", "Quarry placed (2 eaters, no Food)")
	var net: float = float(eco.net_rates().get("food", 0.0))
	check(net < 0.0, "the net Food rate is negative (%s/s)" % str(net))
	var amber: Color = sb.get_script().get_script_constant_map().get("LOW_FOOD_COLOR", Color.TRANSPARENT)
	check(amber != Color.TRANSPARENT and amber.r > 0.8 and amber.g > 0.7 and amber.b < 0.75,
		"the stock bar has an amber resting colour (%s)" % str(amber))
	var food: Label = sb.amount_label("food")
	check(food != null, "the stock bar shows Food")
	eco.resources.stock["food"] = 50.0   # below the 100 cap, so not the "full" gold
	sb.refresh(eco)
	sb._process(0.5)   # let D3's pop settle: we read the resting colour
	check(food.get_theme_color("font_color") == sb.FONT_COLOR, "plenty of Food: normal colour")
	check(sb.text == eco.stock_text(), "stock_bar.text unchanged (%s)" % sb.text)
	eco.resources.stock["food"] = 60.0 * (-net)
	sb.refresh(eco)
	sb._process(0.5)
	check(not food.get_theme_color("font_color").is_equal_approx(amber),
		"exactly 60 s of Food left: not amber (%s)" % str(food.get_theme_color("font_color")))
	eco.resources.stock["food"] = 59.0 * (-net)
	sb.refresh(eco)
	sb._process(0.5)
	check(food.get_theme_color("font_color").is_equal_approx(amber),
		"59 s of Food left: amber (%s)" % str(food.get_theme_color("font_color")))
	check(sb.text == eco.stock_text(), "stock_bar.text unchanged when amber (%s)" % sb.text)
	eco.resources.stock["food"] = 0.0
	sb.refresh(eco)
	sb._process(0.5)
	check(food.get_theme_color("font_color").is_equal_approx(sb.HUNGRY_COLOR),
		"Food at 0: red stays red (%s)" % str(food.get_theme_color("font_color")))
	# D3's pop still plays on top of the amber resting colour.
	eco.resources.stock["food"] = 1.5
	sb.refresh(eco)
	sb._process(0.5)
	check(food.get_theme_color("font_color").is_equal_approx(amber), "1.5 Food: amber resting colour")
	eco.resources.stock["food"] = 5.5          # +4: a pop, still under a minute (6 left)
	sb.refresh(eco)
	check(UiAnim.animating(food) and food.get_theme_color("font_color").is_equal_approx(UiAnim.COLOR_UP),
		"a jump flashes on top (%s)" % str(food.get_theme_color("font_color")))
	sb._process(0.4)
	check(food.get_theme_color("font_color").is_equal_approx(amber), "and settles back to amber (%s)" % str(food.get_theme_color("font_color")))
	# net >= 0: no amber even with very little Food
	check(eco.try_place(main.catalog.get_type("farm"), Vector2i(14, 40)) == "", "Farm placed")
	var farm_id: int = eco.model.building_at(Vector2i(14, 40))
	var net2: float = float(eco.net_rates().get("food", 0.0))
	check(net2 >= 0.0, "with a Farm the net Food rate is %s/s" % str(net2))
	eco.resources.stock["food"] = 1.0
	sb.refresh(eco)
	sb._process(0.5)   # let D3's pop (from 5.5 down to 1.0) settle
	check(not food.get_theme_color("font_color").is_equal_approx(amber),
		"net rate >= 0: no amber (%s)" % str(food.get_theme_color("font_color")))
	# the alert state alone (same stock text, same no-signal frame) turns it amber:
	# drop the Farm's yield so the net rate is negative with 5.5 Food (44 s left).
	eco.resources.stock["food"] = 5.5
	sb.refresh(eco)
	sb._process(0.5)   # and let its pop (1.0 up to 5.5) settle
	check(not food.get_theme_color("font_color").is_equal_approx(amber), "5.5 Food at a positive net rate: not amber")
	var same_text: String = eco.stock_text()
	eco.boost[farm_id] = 0.05        # net = 0.025 - 0.15 = -0.125/s -> 44 s left
	main._process(0.3)               # one 0.25 s alert check (and 0.3 s of the town)
	check(eco.stock_text() == same_text, "(setup) the stock text did not change (%s / %s)" % [same_text, eco.stock_text()])
	check(food.get_theme_color("font_color").is_equal_approx(amber),
		"the net rate dropped under 60 s left: amber without a stock-text change (%s)" % str(food.get_theme_color("font_color")))
	check(sb.text == eco.stock_text(), "stock_bar.text unchanged there too (%s)" % sb.text)
	main.queue_free()
	await frames(2)


# --- 4. Unaffordable cost parts in red ------------------------------------------------

func _cost_marks(label: Label) -> Dictionary:
	var out := {}
	if label == null:
		return out
	for c in label.get_children():
		if c is Label and c.has_meta("cost_bad"):
			out[str(c.get_meta("cost_bad"))] = c
	return out


func _test_unaffordable_red() -> void:
	print("4. unaffordable cost parts are red in the three places")
	await _fresh_main()
	var eco: Economy = main.economy
	var red := Color("b85934")
	for r in eco.resources.ids:
		eco.resources.caps.erase(r)
		eco.resources.stock[r] = 100.0
	main.toolbar.set_locked({})
	var bi: int = main.toolbar.type_ids().find("barracks")
	check(bi >= 0 and str(main.catalog.types[bi].id) == "barracks",
		"(setup) Barracks index in the toolbar and catalog (%d)" % bi)
	var barracks: Dictionary = main.catalog.types[bi]
	# --- the toolbar's hover box ---
	eco.resources.stock["stone"] = 0.0
	main.toolbar._on_hover(bi)
	var cost_label: Label = null
	for l in main.toolbar.info_lines():
		if l.text.begins_with("Cost: "):
			cost_label = l
	check(cost_label != null, "the hover box has a Cost line")
	if cost_label != null:
		var want := "Cost: " + eco.amounts_text(eco.cost_of(barracks))
		check(cost_label.text == want, "hover cost text unchanged (%s)" % cost_label.text)
		var marks := _cost_marks(cost_label)
		check(marks.has("stone") and not marks.has("wood"),
			"hover box: only the unaffordable part is marked (%s)" % str(marks.keys()))
		if marks.has("stone"):
			var m: Label = marks["stone"]
			check(m.text == "10S" and m.get_theme_color("font_color") == red,
				"hover box: '10S' is red (%s, %s)" % [m.text, str(m.get_theme_color("font_color"))])
		check(cost_label.get_theme_color("font_color") == main.toolbar.TEXT_COLOR,
			"hover box: the base line colour is unchanged")
	eco.resources.stock["wood"] = 0.0
	main.toolbar._on_hover(bi)
	cost_label = null
	for l in main.toolbar.info_lines():
		if l.text.begins_with("Cost: "):
			cost_label = l
	if cost_label != null:
		var both := _cost_marks(cost_label)
		check(both.has("wood") and both.has("stone"),
			"hover box: two unaffordable parts are both marked (%s)" % str(both.keys()))
	eco.resources.stock["wood"] = 100.0
	eco.resources.stock["stone"] = 100.0
	main.toolbar._on_hover(bi)
	cost_label = null
	for l in main.toolbar.info_lines():
		if l.text.begins_with("Cost: "):
			cost_label = l
	check(cost_label != null and _cost_marks(cost_label).is_empty(),
		"hover box: an affordable cost is not red")
	main.toolbar.hide_info()
	# --- the phone deck's info line ---
	var deck = main.phone_deck
	eco.resources.stock["stone"] = 0.0
	deck._refresh_info(bi)
	check(deck.info_label.text.contains("Cost: 30W 10S") and not deck.info_label.text.contains("["),
		"phone info text unchanged (%s)" % deck.info_label.text.replace("\n", " | "))
	var pmarks := _cost_marks(deck.info_label)
	check(pmarks.has("stone") and not pmarks.has("wood"),
		"phone info: only the unaffordable part is marked (%s)" % str(pmarks.keys()))
	if pmarks.has("stone"):
		var pm: Label = pmarks["stone"]
		check(pm.text == "10S" and pm.get_theme_color("font_color") == red,
			"phone info: '10S' is red (%s, %s)" % [pm.text, str(pm.get_theme_color("font_color"))])
	eco.resources.stock["stone"] = 100.0
	deck._refresh_info(bi)
	check(_cost_marks(deck.info_label).is_empty(), "phone info: an affordable cost is not red")
	deck._refresh_info(-1)
	check(_cost_marks(deck.info_label).is_empty(), "phone info: no cost line, no red marks")
	# --- the Research panel's rows ---
	eco.resources.stock["stone"] = 0.0
	main.research_panel.refresh()
	var row: Dictionary = main.research_panel.rows["masonry"]
	check(str(row.cost.text) == "30W 30S  45s", "Research row cost text unchanged (%s)" % str(row.cost.text))
	var rmarks := _cost_marks(row.cost)
	check(rmarks.has("stone") and not rmarks.has("wood"),
		"Research row: only the unaffordable part is marked (%s)" % str(rmarks.keys()))
	if rmarks.has("stone"):
		var rm: Label = rmarks["stone"]
		check(rm.text == "30S" and rm.get_theme_color("font_color") == red,
			"Research row: '30S' is red (%s, %s)" % [rm.text, str(rm.get_theme_color("font_color"))])
	eco.resources.stock["stone"] = 100.0
	main.research_panel.refresh()
	check(_cost_marks(row.cost).is_empty(), "Research row: an affordable cost is not red")
	main.queue_free()
	await frames(2)


# --- 7. The training queue on the flag ("3/10") and in the click message --------------

func _flag_text(fv: Node, f: Dictionary) -> String:
	if not fv.has_method("flag_text"):
		return ""
	return str(fv.flag_text(f))


func _qol_drag(from: Vector2, to: Vector2) -> void:
	motion(from)
	button(MOUSE_BUTTON_LEFT, from, true)
	motion(from + (to - from) * 0.5)
	motion(to)
	button(MOUSE_BUTTON_LEFT, to, false)


## A clear 6 x 2 block near the middle of the view (a 2x2 Barracks + room to pull).
func _qol_spot() -> Vector2i:
	var b: Rect2i = main.model.bounds
	var mid := Vector2i(main.camera.cam / 16.0)
	for y in range(maxi(b.position.y + 1, mid.y - 8), mini(b.end.y - 4, mid.y + 12)):
		for x in range(maxi(b.position.x + 1, mid.x - 8), mini(b.end.x - 8, mid.x + 12)):
			var ok := true
			for dy in 2:
				for dx in 6:
					var c := Vector2i(x + dx, y + dy)
					if not main.model.is_free(c) or not main.army.walkable(c):
						ok = false
						break
				if not ok:
					break
			if ok:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func _test_training_queue_flag() -> void:
	print("7. the flag shows the training queue (3/10)")
	await _fresh_main()
	var eco: Economy = main.economy
	var a: Armies = main.armies
	for r in eco.resources.ids:
		eco.resources.caps[r] = 1.0e9
		eco.resources.stock[r] = 5000.0
	eco.base_population = 200
	main.toolbar.deselect()
	var spot := _qol_spot()
	check(spot != Vector2i(-1, -1), "a clear 6 x 2 block for the Barracks (%s)" % str(spot))
	if spot == Vector2i(-1, -1):
		return
	var bsize: Vector2i = main.catalog.get_type("barracks").size
	main.model.place("barracks", spot, bsize)
	for r in eco.resources.ids:
		eco.resources.caps[r] = 1.0e9
	var bid: int = main.model.building_at(spot)
	check(bid != GridModel.NO_BUILDING and main.barracks.is_barracks(bid), "a Barracks stands (%d)" % bid)
	var bpx := Vector2(spot) * 16.0 + Vector2(bsize) * 8.0
	var fv = main.town.flags_view
	# The first click, queue empty: today's recruit hint (word for word).
	click(MOUSE_BUTTON_LEFT, scr(bpx))
	check(main.toolbar.status_text().contains("drag its roof flag"),
		"an empty queue: the click still says drag its roof flag (%s)" % main.toolbar.status_text())
	var before: int = a.flags.size()
	_qol_drag(scr(bpx), scr(bpx + Vector2(40, 0)))
	check(a.flags.size() == before + 1, "a pull planted a flag (%d)" % (a.flags.size() - before))
	if a.flags.size() != before + 1:
		return
	var f: Dictionary = a.flags[before]
	var fid := int(f.id)
	var want: int = a.pending_of(fid)
	check(want == 10 and a.count_of(fid) == 0, "right after the pull: 0 ready, 10 pending (%d / %d)" % [a.count_of(fid), want])
	check(_flag_text(fv, f) == "0/10", "right after a pull the flag says 0/10 (%s)" % _flag_text(fv, f))
	for i in 3:
		main.barracks.tick(4.0)
	await frames(2)
	f = a.flag_of(fid)
	check(a.count_of(fid) == 3 and a.pending_of(fid) == 7,
		"three trained: 3 ready, 7 pending (%d / %d)" % [a.count_of(fid), a.pending_of(fid)])
	check(_flag_text(fv, f) == "3/10", "while training the flag says 3/10 (%s)" % _flag_text(fv, f))
	# Clicking the building with a queue names the queue, not the recruit hint.
	main._message_left = 0.0
	main._on_building_clicked(bid)
	check(main.toolbar.status_text() == main.barracks.status_text(bid)
		and main.toolbar.status_text().contains("Training Shieldman")
		and main.toolbar.status_text().contains("7 soldiers queued"),
		"clicking the Barracks with a queue says what is queued (%s)" % main.toolbar.status_text())
	# Finish the queue: the flag is the plain count again.
	for i in 7:
		main.barracks.tick(4.0)
	await frames(2)
	f = a.flag_of(fid)
	check(a.count_of(fid) == 10 and a.pending_of(fid) == 0,
		"trained: 10 ready, nothing pending (%d / %d)" % [a.count_of(fid), a.pending_of(fid)])
	check(_flag_text(fv, f) == "10", "when done the flag shows the plain count (%s)" % _flag_text(fv, f))
	main._message_left = 0.0
	main._on_building_clicked(bid)
	check(main.toolbar.status_text().contains("drag its roof flag"),
		"an empty queue again: the recruit hint is back (%s)" % main.toolbar.status_text())
	# The Archery Range behaves the same way with an Archer pull.
	var asize: Vector2i = main.catalog.get_type("archery_range").size
	var aspot := _qol_spot()
	check(aspot != Vector2i(-1, -1), "a clear block for the Archery Range (%s)" % str(aspot))
	if aspot != Vector2i(-1, -1):
		main.model.place("archery_range", aspot, asize)
		for r in eco.resources.ids:
			eco.resources.caps[r] = 1.0e9
		var aid: int = main.model.building_at(aspot)
		var apx := Vector2(aspot) * 16.0 + Vector2(asize) * 8.0
		var n0: int = a.flags.size()
		click(MOUSE_BUTTON_LEFT, scr(apx))
		_qol_drag(scr(apx), scr(apx + Vector2(40, 0)))
		check(a.flags.size() == n0 + 1, "an Archery Range pull plants a flag")
		if a.flags.size() == n0 + 1:
			var af: Dictionary = a.flags[n0]
			check(_flag_text(fv, af) == "0/%d" % a.pending_of(int(af.id)),
				"its flag shows the queue too (%s)" % _flag_text(fv, af))
			main.barracks.tick(4.0)
			await frames(2)
			af = a.flag_of(int(af.id))
			check(_flag_text(fv, af) == "1/10", "one Archer in: 1/10 (%s)" % _flag_text(fv, af))
			main._message_left = 0.0
			main._on_building_clicked(aid)
			check(main.toolbar.status_text() == main.barracks.status_text(aid)
				and main.toolbar.status_text().contains("Training Archer")
				and main.toolbar.status_text().contains("soldiers queued"),
				"clicking the Archery Range says what is queued (%s)" % main.toolbar.status_text())
	main.queue_free()
	await frames(2)
