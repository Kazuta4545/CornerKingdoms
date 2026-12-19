extends "res://tests/test_base.gd"
## Runs the real main scene for 60 real seconds (frame timer, not a simulation)
## and checks the production rates and the on-screen stockpile text. Run:
##   godot --headless --path . -s res://tests/test_live_production.gd
## Options (after --):  --seconds=10   --shot=C:/path/shot.png (needs a window)


func check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("  ok   ", label)
	else:
		_fails += 1
		print("  FAIL ", label)


func _initialize() -> void:
	var seconds := 60.0
	var shot := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seconds="):
			seconds = float(a.substr(10))
		elif a.begins_with("--shot="):
			shot = a.substr(7)

	# Own settings file with a clean start: the player's user://settings.cfg
	# (game speed x2/x3 is Engine.time_scale) must never change this run, a
	# settings write must not overwrite their file, and saves go to test files.
	SettingsStore.default_path = "user://test_live_production.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsStore.default_path))
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	check(main.settings.path != "user://settings.cfg",
		"the real scene runs on a test settings file, not the player's (%s)" % main.settings.path)
	check(SaveGame.path_for(SaveGame.MANUAL) != "user://savegame.json"
		and SaveGame.path_for(SaveGame.AUTO) != "user://autosave.json",
		"saves go to test files, not the player's (%s, %s)" % [SaveGame.path_for(SaveGame.MANUAL), SaveGame.path_for(SaveGame.AUTO)])
	var e: Economy = main.economy
	var cat: BuildingCatalog = main.catalog
	# The player's own settings can sit at x2/x3, which is Engine.time_scale: this
	# suite compares the stock against REAL seconds, so pin the speed to x1 or the
	# 60 s timer and the production clock disagree (a run at x3 finished in 19.8 s).
	main.settings.speed = 1
	Engine.time_scale = 1.0
	check(is_equal_approx(Engine.time_scale, 1.0), "game speed pinned to x1 for a real-second run")

	# A normal opening from the real starting stockpile, then a richer town.
	# The Keep comes first (free), south of the Black Crag's keep-free zone. Influence rules are tested in
	# test_influence.gd; here the whole map counts as inside so the old layout works.
	check(e.try_place(cat.get_type("keep"), Vector2i(10, 34)) == "", "Keep placed")
	main.territory.bonus = 99.0
	main.territory._dirty = true
	main.camera.set_cam(Vector2i.ZERO)
	var label0: String = main.stock_label.text
	print("  start label: ", label0)
	check(label0 == e.stock_text(), "label shows the stockpile at start")
	for step in [["house", Vector2i(0, 21)], ["storehouse", Vector2i(3, 21)],
			["woodcutter", Vector2i(4, 21)], ["farm", Vector2i(0, 24)]]:
		check(e.try_place(cat.get_type(step[0]), step[1]) == "", "opening: %s" % step[0])
	e.resources.add("wood", 100)
	e.resources.add("food", 40)
	e.resources.add("stone", 20)
	for step in [["house", Vector2i(6, 21)], ["quarry", Vector2i(3, 24)], ["market", Vector2i(6, 24)]]:
		check(e.try_place(cat.get_type(step[0]), step[1]) == "", "then: %s" % step[0])

	var rates := e.net_rates()   # production minus Food upkeep
	print("  net rates per second: ", rates, "  (upkeep ", e.upkeep_rates(), ")")
	var before := e.resources.snapshot()
	var t0 := Time.get_ticks_usec()
	var label_changes := 0
	var last_label: String = main.stock_label.text
	var timer := create_timer(seconds)
	while timer.time_left > 0.0:
		await process_frame
		if main.stock_label.text != last_label:
			label_changes += 1
			last_label = main.stock_label.text
	var elapsed := (Time.get_ticks_usec() - t0) / 1_000_000.0
	print("  ran %.2f s of real time" % elapsed)

	for r in rates:
		var got: float = e.resources.get_amount(r) - before[r]
		var want: float = rates[r] * elapsed
		print("  %s: +%.2f (expected %.2f/s x %.2f s = %.2f)" % [r, got, rates[r], elapsed, want])
		check(absf(got - want) <= maxf(0.05 * want, 0.1), "%s matches its rate within 5%%" % r)
	print("  end label: ", main.stock_label.text, "  (changed %d times)" % label_changes)
	check(main.stock_label.text == e.stock_text(), "label matches the stockpile at the end")
	check(label_changes >= int(seconds) / 2, "label updated live while running")

	if shot != "" and DisplayServer.get_name() != "headless":
		main.toolbar.select_index(5)  # Market: too expensive now -> red highlight
		var p := Vector2(10 * 16 + 8, 8 * 16 + 8)
		var ev := InputEventMouseMotion.new()
		ev.position = p
		ev.global_position = p
		root.push_input(ev)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shot)
		print("  screenshot saved: ", shot)

	finish("live production tests")
