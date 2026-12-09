extends "res://tests/test_base.gd"
## G key = "give jobs": the Auto press of the People panel, with the panel open
## or closed. In the dungeon view it says why, exactly like V. The Auto tip
## says "Auto (G)".
##   godot --headless --path . -s res://tests/test_g_key.gd

const Village := preload("res://scripts/village.gd")
const AchievementsScript := preload("res://scripts/achievements.gd")
const PATH := "user://test_g_key.cfg"
const ACH_PATH := "user://test_g_key_achievements.json"


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	AchievementsScript.file_override = ACH_PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ACH_PATH))
	Village.forced = 1
	var m: Node = await new_main()
	for r in ["food", "wood", "stone", "gold"]:
		m.economy.resources.caps[r] = 100.0
	# A Keep, a Farm (1 Farmer slot) and a Quarry (2 Miner slots).
	check(m.economy.try_place(m.catalog.get_type("keep"), Vector2i(22, 38)) == "", "(set-up) Keep")
	check(m.economy.try_place(m.catalog.get_type("farm"), Vector2i(26, 35)) == "", "(set-up) Farm")
	check(m.economy.try_place(m.catalog.get_type("quarry"), Vector2i(18, 41)) == "", "(set-up) Quarry")
	await frames(2)
	var panel = m.village.people_panel
	var j: Jobs = m.economy.jobs
	# 1. The button's line, for comparison.
	reset(j, m)
	await frames(2)
	panel.open()
	await frames(2)
	click_control(panel.auto_button)
	await frames(2)
	var button_line: String = m.toolbar._status.text
	check(button_line == "Auto: 1 Farmer, 2 Miner", "(set-up) the Auto button: '%s'" % button_line)
	# 2. G with the panel open: same line, same villagers, panel stays open.
	reset(j, m)
	await frames(2)
	check(panel.is_open() and j.idle() == 3, "(set-up) panel open, 3 idle")
	key(KEY_G)
	await frames(2)
	check(j.count("farmer") == 1 and j.count("miner") == 2 and j.idle() == 0, "G with the panel open assigns like the button (%s)" % str(j.assigned))
	check(m.toolbar._status.text == button_line, "G with the panel open: same message line ('%s')" % m.toolbar._status.text)
	check(panel.is_open(), "...and the panel stays open")
	check(panel.info.text.begins_with("Auto: "), "...its info line shows the result too ('%s')" % panel.info.text)
	# 3. G with the panel closed: same line, same villagers.
	panel.close()
	reset(j, m)
	await frames(2)
	check(not panel.is_open() and j.idle() == 3, "(set-up) panel closed, 3 idle")
	key(KEY_G)
	await frames(2)
	check(j.count("farmer") == 1 and j.count("miner") == 2 and j.idle() == 0, "G with the panel closed assigns too (%s)" % str(j.assigned))
	check(m.toolbar._status.text == button_line, "G with the panel closed: same message line ('%s')" % m.toolbar._status.text)
	check(not panel.is_open(), "...and it does not open the panel")
	# 4. G in the dungeon view: the V message, nobody assigned.
	reset(j, m)
	j.pool = 2
	var cave_id := ""
	for c in m.caves.caves:
		if not m.dungeons.def_for(str(c.id)).is_empty():
			cave_id = str(c.id)
			break
	var w: Node2D = m.dungeons.world(cave_id) if cave_id != "" else null
	check(w != null, "(set-up) a dungeon under cave '%s'" % cave_id)
	if w != null:
		w.start_run()
		m.dungeons.show_view(cave_id)
		await frames(2)
		check(m.dungeons.viewing == cave_id, "(set-up) in the dungeon view")
		key(KEY_G)
		await frames(2)
		check(j.idle() == 2, "G in the dungeon: nobody gets a job (idle %d)" % j.idle())
		check(m.toolbar._status.text == "Villagers live in the town: T for town view", "G in the dungeon: '%s'" % m.toolbar._status.text)
		m.dungeons.show_view("")
		await frames(2)
	# 5. The tip.
	check(panel.AUTO_TIP.begins_with("Auto (G): "), "the Auto tip starts 'Auto (G): ' ('%s')" % panel.AUTO_TIP)
	m.free()
	Village.forced = -1
	AchievementsScript.file_override = ""
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ACH_PATH))
	finish("G key tests")


## 3 idle villagers, Food short (10) so the Farmer comes first, then the Miners.
func reset(j: Jobs, m: Node) -> void:
	for job in j.ids():
		j.assigned[job] = 0
	j.pool = 3
	for r in ["food", "wood", "stone", "gold"]:
		m.economy.resources.stock[r] = 10.0 if r == "food" else 60.0
