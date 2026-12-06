extends SceneTree
## Writes tests/fixtures/phone_portrait.json: a village with a Keep, two Houses,
## a Farm, a Storehouse and a Barracks, and plenty of stock, for the portrait
## phone run (tests/phone_portrait.js) to load by touch and train a soldier.
## Run it after a change to the save format:
##   godot --headless --path . -s res://tests/phone_fixture.gd

const Village := preload("res://scripts/village.gd")
const OUT := "res://tests/fixtures/phone_portrait.json"


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	Village.forced = 1
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.toolbar.set_locked({})
	# stock first (a Barracks costs 30 wood and 10 stone; all inside the first ring)
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 400.0
	for step in [["keep", Vector2i(22, 18)], ["house", Vector2i(19, 17)], ["house", Vector2i(19, 21)],
			["farm", Vector2i(26, 20)], ["storehouse", Vector2i(24, 22)], ["barracks", Vector2i(26, 18)]]:
		var why: String = main.economy.try_place(main.catalog.get_type(step[0]), step[1])
		print("place %s at %s: %s" % [step[0], step[1], "ok" if why == "" else why])
	main.economy.resources.changed.emit()
	main.camera.jump_to(Vector2(24 * 16, 20 * 16))
	var err: String = main.save_game("manual")
	var text := FileAccess.get_file_as_string(SaveGame.path_for("manual"))
	print("save: %s, %d bytes, from %s" % [err if err != "" else "written", text.length(),
		ProjectSettings.globalize_path(SaveGame.path_for("manual"))])
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	print("wrote ", ProjectSettings.globalize_path(OUT))
	Village.forced = -1
	quit(0)
