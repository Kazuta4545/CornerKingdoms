extends SceneTree
## Difficulty slider through the real main scene. Run:
##   godot --headless --path . -s res://tests/test_difficulty.gd
## Covers: legal values and names, 100 % = the data's numbers exactly, moving
## the slider while enemies are alive (HP keeps its share, whole numbers,
## 1 <= hp <= max, "cur/max" text), damage, new cave waves and dungeon runs,
## soldiers never change, the Settings row (text, saved to settings.cfg and
## read back), the Settings page still fits 256 px, and a save loaded at
## another difficulty following today's slider.
## Uses its own settings file so no other suite ever sees a changed slider.

const SETTINGS := "user://test_difficulty_settings.cfg"
var _fails := 0
var _passes := 0
var units_data: Dictionary
var dungeon_data: Dictionary


func check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
	else:
		_fails += 1
		print("FAIL: ", label)


func frames(n: int) -> void:
	for _i in n:
		await process_frame


func new_main() -> Node:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(2)
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.dungeons.set_process(false)
	return main


func whole(u: Dictionary) -> bool:
	return typeof(u.hp) == TYPE_INT and typeof(u.max_hp) == TYPE_INT and u.hp >= 1 and u.hp <= u.max_hp


func _initialize() -> void:
	SettingsStore.default_path = SETTINGS
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	units_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/units.json"))
	dungeon_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/dungeons.json"))
	test_values()
	var main := await new_main()
	test_default(main)
	test_live_change(main)
	test_dungeon(main)
	await test_menu_row(main)
	await test_save_at_other_difficulty(main)
	main.queue_free()
	await frames(2)
	for f in [SETTINGS, SaveGame.path_for(SaveGame.MANUAL)]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	print("difficulty tests: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)


func test_values() -> void:
	check(SettingsStore.new().difficulty == 100, "default difficulty 100 %")
	check(SettingsStore.clean_difficulty(113) == 125 and SettingsStore.clean_difficulty(0) == 50
		and SettingsStore.clean_difficulty(999) == 200 and SettingsStore.clean_difficulty("hard") == 100
		and SettingsStore.clean_difficulty(75.0) == 75, "values snap to 50..200 in steps of 25, junk = 100")
	check(SettingsStore.difficulty_name(50) == "Very easy" and SettingsStore.difficulty_name(100) == "Normal"
		and SettingsStore.difficulty_name(150) == "Harder" and SettingsStore.difficulty_name(200) == "Brutal+",
		"difficulty names")
	var s := SettingsStore.new()
	s.difficulty = 175
	check(s.save() == OK, "settings saved")
	var r := SettingsStore.new()
	check(r.load_file() and r.difficulty == 175, "difficulty read back from settings.cfg (%d)" % r.difficulty)
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("game", "difficulty", "lots")
	cfg.save(SETTINGS)
	check(r.load_file() and r.difficulty == 100, "broken value falls back to 100")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))


## 100 %: every number straight from the data.
func test_default(main: Node) -> void:
	main.caves.tick(0.0)
	var foes: Array = main.army.enemies()
	var bh := int(units_data.units.burrowling.hp)
	check(foes.size() > 0 and foes.all(func(u): return u.hp == bh and u.max_hp == bh and u.base_hp == bh),
		"100 %%: Burrowlings have the data's %d HP" % bh)
	check(main.army.enemy_scale == 1.0, "100 %: scale 1.0")
	check(main.army.damage_of(foes[0]) == int(units_data.units.burrowling.damage), "100 %: Burrowling damage from data")
	var sold: Array = main.army.spawn_party("melee", 3, Vector2i(24, 20))
	check(sold.all(func(u): return u.max_hp == int(units_data.units.melee.hp) and not u.has("base_hp")),
		"soldiers untouched (no base_hp, data HP)")
	check(main.army.damage_of(sold[0]) == int(units_data.units.melee.damage), "soldier damage from data")


func test_live_change(main: Node) -> void:
	var army = main.army
	var foes: Array = army.enemies()
	var a: Dictionary = foes[0]
	var b: Dictionary = foes[1]
	var c: Dictionary = foes[2]
	army.damage(a, 3)    # 7/10
	army.damage(c, 9)    # 1/10
	main.set_difficulty(150)
	check(a.max_hp == 15 and a.hp == 11, "150 %%: hurt 7/10 -> %d/%d (keeps its share, rounded)" % [a.hp, a.max_hp])
	check(b.max_hp == 15 and b.hp == 15, "150 %%: full 10/10 -> %d/%d" % [b.hp, b.max_hp])
	check(c.hp == 2 and c.max_hp == 15, "150 %%: 1/10 -> %d/%d" % [c.hp, c.max_hp])
	check(army.enemies().all(whole), "every enemy: whole numbers, 1 <= hp <= max")
	check(army.hp_text(a) == "11/15", "cur/max text '%s'" % army.hp_text(a))
	check(army.damage_of(a) == 3, "150 %%: Burrowling hits for 3 (%d)" % army.damage_of(a))
	var s: Dictionary = army.soldiers()[0]
	check(s.max_hp == 12 and s.hp == 12 and army.damage_of(s) == 3, "soldiers unchanged at 150 %")
	# A real hit at 150 %.
	var hp0: int = s.hp
	army._attack(a, s)
	check(s.hp == hp0 - 3, "a Burrowling hit really takes 3 HP at 150 %% (%d -> %d)" % [hp0, s.hp])
	# Down to 50 %.
	main.set_difficulty(50)
	check(a.max_hp == 5 and a.hp == 4, "50 %%: 11/15 -> %d/%d" % [a.hp, a.max_hp])
	check(c.max_hp == 5 and c.hp == 1, "50 %%: 2/15 -> %d/%d (never below 1)" % [c.hp, c.max_hp])
	check(army.damage_of(a) == 1, "50 %%: Burrowling hits for 1 (%d)" % army.damage_of(a))
	check(army.enemies().all(whole), "50 %: every enemy whole, 1 <= hp <= max")
	main.set_difficulty(75)
	check(army.damage_of(a) == 2 and a.max_hp == 8, "75 %%: damage %d, max %d" % [army.damage_of(a), a.max_hp])
	# Back to 100 %: the data's max again.
	main.set_difficulty(100)
	check(army.enemies().all(func(u): return u.max_hp == 10 and whole(u)), "back at 100 %: max 10 for all")
	check(b.hp == 10, "a full enemy is full again (%d)" % b.hp)
	# New wave at 200 %: spawns with 20 HP.
	main.set_difficulty(200)
	var den: Dictionary = main.caves.get_cave("den")
	for u in army.enemies().filter(func(x): return x.cave == "den"):
		army.kill(u)
	main.caves.tick(10.0)
	var fresh: Array = army.enemies().filter(func(x): return x.cave == "den")
	check(den.wave == 2 and fresh.size() == 4 and fresh.all(func(u): return u.max_hp == 20 and u.hp == 20 and u.base_hp == 10),
		"a new wave at 200 %% spawns with 20/20 HP (%d foes)" % fresh.size())
	check(fresh.size() == int(den.waves[1]), "enemy count not changed by difficulty")
	main.set_difficulty(100)


func test_dungeon(main: Node) -> void:
	main.set_difficulty(150)
	var w: Node2D = main.dungeons.world("hollow")
	check(w.army.enemy_scale == 1.5, "a new dungeon world starts at today's difficulty")
	w.set_process(false)
	w.army.animate = false
	w.start_run()
	var sk: Array = w.army.enemies().filter(func(u): return u.kind == "skeleton")
	var boss: Dictionary = w.army.get_unit(w.boss_uid)
	var door: Dictionary = w.army.get_unit(w.door_uid)
	var U: Dictionary = dungeon_data.units
	check(sk.all(func(u): return u.max_hp == roundi(float(U.skeleton.hp) * 1.5)), "150 %%: skeletons %d HP" % sk[0].max_hp)
	check(boss.max_hp == roundi(float(U.boss.hp) * 1.5) and door.max_hp == roundi(float(U.door.hp) * 1.5),
		"150 %%: boss %d, door %d" % [boss.max_hp, door.max_hp])
	check(w.army.damage_of(boss) == roundi(float(U.boss.damage) * 1.5), "150 %%: boss cleave %d" % w.army.damage_of(boss))
	w.army.damage(boss, 30)
	main.set_difficulty(100)
	check(boss.max_hp == int(U.boss.hp) and whole(boss), "slider to 100 %%: boss %d/%d live" % [boss.hp, boss.max_hp])
	check(boss.hp == roundi(float(120 - 30) / 120.0 * 80.0), "boss keeps its share (%d)" % boss.hp)
	check(w.army.damage_of(boss) == int(U.boss.damage), "boss damage back to the data's")
	# Level 2 + difficulty stack: level first, then difficulty.
	w._end_run(false)
	w.level = 2
	main.set_difficulty(150)
	w.start_run()
	var sk2: Dictionary = w.army.enemies().filter(func(u): return u.kind == "skeleton")[0]
	var lvl2 := roundi(float(U.skeleton.hp) * (1.0 + float(dungeon_data.scaling.hp_per_level)))
	check(sk2.base_hp == lvl2 and sk2.max_hp == roundi(lvl2 * 1.5), "level 2 at 150 %%: skeleton %d -> %d HP" % [lvl2, sk2.max_hp])
	w._end_run(false)
	w.level = 1
	main.set_difficulty(100)


func test_menu_row(main: Node) -> void:
	var menu: Control = main.menu
	main.open_menu()
	menu.show_settings()
	await frames(2)
	check(menu.difficulty_slider.value == 100 and menu.difficulty_value.text == "100%"
		and menu.difficulty_name.text == "Difficulty: Normal", "Settings row shows 100% Normal")
	check(menu.difficulty_slider.min_value == 50 and menu.difficulty_slider.max_value == 200 and menu.difficulty_slider.step == 25,
		"slider 50..200 in steps of 25")
	var foe: Dictionary = main.army.enemies()[0]
	menu.difficulty_slider.value = 125
	check(menu.difficulty_value.text == "125%" and menu.difficulty_name.text == "Difficulty: Hard", "row text follows the slider")
	check(main.settings.difficulty == 125 and main.army.enemy_scale == 1.25, "slider changes the game at once")
	check(foe.max_hp == roundi(float(foe.base_hp) * 1.25) and whole(foe), "...enemies on the map rescaled (%d/%d) while paused" % [foe.hp, foe.max_hp])
	var cfg := ConfigFile.new()
	check(cfg.load(SETTINGS) == OK and int(cfg.get_value("game", "difficulty", 0)) == 125, "saved to settings.cfg [game] difficulty")
	var pr: Rect2 = menu.panel.get_global_rect()
	check(Rect2(0, 0, 256, 256).encloses(pr), "Settings page still fits the 256 px window (%s)" % pr)
	menu.show_main()
	await frames(1)
	pr = menu.panel.get_global_rect()
	check(Rect2(0, 0, 256, 256).encloses(pr), "menu page with Save/Load still fits (%s)" % pr)
	menu.close()
	main.set_difficulty(100)
	menu.difficulty_slider.set_value_no_signal(100)
	main.settings.save()


## Saved at 100 %, loaded at 150 %: the loaded enemies follow the slider.
func test_save_at_other_difficulty(main: Node) -> void:
	var foe: Dictionary = main.army.enemies()[0]
	main.army.damage(foe, 2)
	check(main.save_game(SaveGame.MANUAL) == "", "saved at 100 %")
	var r: Dictionary = SaveGame.read(SaveGame.path_for(SaveGame.MANUAL))
	var saved_hp := -1
	for u in r.state.army.units:
		if u.uid == foe.uid:
			saved_hp = u.hp
	check(saved_hp == foe.hp and foe.max_hp == 10, "the save holds the enemy at %d/10" % saved_hp)
	main.settings.difficulty = 150
	main.settings.save()
	main.process_mode = Node.PROCESS_MODE_DISABLED
	SaveGame.pending = {"state": r.state, "label": "Loaded", "scale": 1}
	var nm: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(nm)
	var f2: Dictionary = nm.army.get_unit(foe.uid)
	check(nm.settings.difficulty == 150 and nm.army.enemy_scale == 1.5, "loaded game uses today's slider (150 %)")
	check(f2.max_hp == 15 and f2.hp == clampi(roundi(saved_hp / 10.0 * 15.0), 1, 15),
		"a %d/10 enemy from the save is %d/%d at 150 %%" % [saved_hp, f2.hp, f2.max_hp])
	check(nm.army.enemies().all(whole), "all loaded enemies whole numbers")
	nm.queue_free()
	await frames(2)
	main.process_mode = Node.PROCESS_MODE_INHERIT
	main.settings.difficulty = 100
	main.settings.save()
