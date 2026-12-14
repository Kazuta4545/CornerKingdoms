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
