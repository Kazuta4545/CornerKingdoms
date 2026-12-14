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
