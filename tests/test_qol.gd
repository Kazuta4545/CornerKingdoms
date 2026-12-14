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
