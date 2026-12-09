extends "res://tests/test_base.gd"
## The enemy bot's skill level (scripts/bots.gd, data/bots.json) and the two
## picker buttons on the start screen.
##   godot --headless --path . -s res://tests/test_bots.gd
##
## 1. The four levels are there, in order, with names.
## 2. Intermediate changes NOTHING: tuning it over data/hostile_settlements.json
##    gives the same numbers back, so today's balance is untouched.
## 3. Expert really is harsher: first raid at 180 s against 300 s, at least 3
##    raiders in the first party against 2.
## 4. No bot and Beginner never send a raid: 900 s with a Keep placed and the
##    clan sends nothing.
## 5. SettingsStore keeps the level, and junk falls back to intermediate.
## 6. The start screen's Map and Bot buttons cycle their lists and Start uses
##    what they show.

const BotsScript := preload("res://scripts/bots.gd")
const Village := preload("res://scripts/village.gd")
const DT := 0.1


func _initialize() -> void:
	SettingsStore.default_path = "user://test_bots.cfg"
	Village.forced = 1
	_test_levels()
	_test_intermediate_is_today()
	_test_settings()
	await _test_expert()
	await _test_no_raids("none")
	await _test_start_screen_picks()
	await _test_new_game_bot()
	BotsScript.set_level("intermediate")   # never leak a level into another suite
	Village.forced = -1
	finish("bot level tests")


func _test_levels() -> void:
	var ids: Array = BotsScript.ids()
	check(ids == ["none", "beginner", "intermediate", "expert"], "four levels in start-screen order: %s" % str(ids))
	check(BotsScript.name_of("expert") == "Expert" and BotsScript.name_of("none") == "No bot",
		"names come from the data (%s / %s)" % [BotsScript.name_of("none"), BotsScript.name_of("expert")])
	check(BotsScript.has_raids("beginner") and BotsScript.has_raids("intermediate") and BotsScript.has_raids("expert"),
		"every level above No bot sends raids")
	check(not BotsScript.has_raids("none"), "no bot sends nothing")
	check(not BotsScript.has_clan("none") and BotsScript.has_clan("beginner"), "no bot has no clan; beginner has one")
	BotsScript.set_level("nonsense")
	check(BotsScript.current() == "intermediate", "a junk level plays as intermediate (%s)" % BotsScript.current())


func _test_intermediate_is_today() -> void:
	BotsScript.set_level("intermediate")
	var hostile = JSON.parse_string(FileAccess.get_file_as_string("res://data/hostile_settlements.json"))
	var tuned: Dictionary = BotsScript.tune(hostile, "intermediate")
	check(tuned == hostile, "intermediate leaves every settlement number alone")
	var expert: Dictionary = BotsScript.tune(hostile, "expert")
	check(int(expert.first_raid) == 180 and float(expert.interval) == 90.0
		and int(expert.party_size) == 3 and int(expert.maximum_party) == 9,
		"expert: first raid %s, interval %s, party %s up to %s" % [expert.first_raid, expert.interval, expert.party_size, expert.maximum_party])
	check(int(expert.minimum_interval) == 45, "expert's fastest interval is %s s" % expert.minimum_interval)
	# Jamie (2026-12-07): the levels are a ladder of how aggressive the
	# settlements are, so beginner must be gentler than today and expert harsher.
	var beginner: Dictionary = BotsScript.tune(hostile, "beginner")
	check(int(beginner.first_raid) > int(hostile.first_raid)
		and int(beginner.maximum_party) < int(hostile.maximum_party),
		"beginner is gentler than intermediate: first raid %s s (was %s), party up to %s (was %s)" %
		[beginner.first_raid, hostile.first_raid, beginner.maximum_party, hostile.maximum_party])
	check(int(beginner.first_raid) > int(expert.first_raid) and int(beginner.maximum_party) < int(expert.maximum_party),
		"and beginner sits below expert (first raid %s vs %s)" % [beginner.first_raid, expert.first_raid])


func _test_settings() -> void:
	var path := "user://test_bots_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var s := SettingsStore.new(path)
	check(s.bot == "intermediate", "a fresh settings file defaults to intermediate (%s)" % s.bot)
	s.bot = "expert"
	check(s.save() == OK, "settings save")
	var back := SettingsStore.new(path)
	back.load_file()
	check(back.bot == "expert", "the level survives a save/load (%s)" % back.bot)
	check(SettingsStore.clean_bot("banana") == "intermediate" and SettingsStore.clean_bot(7) == "intermediate",
		"junk and old files fall back to intermediate")
	check(SettingsStore.clean_bot("beginner") == "beginner", "a real level is kept")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## A town with a Keep, the raid clock running on its own, and nothing else.
## Main._ready applies SettingsStore.bot, so the level is set BOTH in the
## settings and in Bots after the world exists (as a real launch would).
func town_for_raids(level: String) -> Node:
	var m: Node = await new_main()
	m.army.animate = false
	m.raids.set_process(false)
	m.caves.set_process(false)
	m.economy.resources.stock["wood"] = 9999.0
	m.economy.resources.stock["stone"] = 9999.0
	m.settings.bot = level
	BotsScript.set_level(level)
	m.economy.try_place(m.catalog.get_type("keep"), Vector2i(22, 36))
	# The clock starts at the Keep, so it takes the level's first-raid time now
	# (faction_state was built in _ready, before the level was known).
	m.raids.faction_state.next_in = float(BotsScript.tune(m.raids.hostile, level).get("first_raid", 300.0))
	m.raids.faction_state.elapsed = 0.0
	m.raids.faction_state.stage = 0
	return m


## Ticks the raid clock; returns {first: seconds until the first raid (-1 = none),
## size: that party's size}.
func raid_outcome(m: Node, seconds: float) -> Dictionary:
	var first := -1.0
	var size := 0
	var t := 0.0
	var sent0 := int(m.raids.faction_state.get("sent", 0))
	while t < seconds:
		m.raids.tick(DT)
		m.army.step(DT)
		t += DT
		if first < 0.0 and int(m.raids.faction_state.get("sent", 0)) > sent0:
			first = snappedf(t, DT)
			size = m.raids.raiders().size()
	return {"first": first, "size": size}


func _test_expert() -> void:
	var m: Node = await town_for_raids("expert")
	var r: Dictionary = raid_outcome(m, 200.0)
	print("B expert: first raid at %.1f s with %d raiders" % [r.first, r.size])
	check(r.first > 0.0 and r.first <= 182.0, "expert's first raid lands at %.1f s (180 s)" % r.first)
	check(r.size >= 3, "and brings %d raiders, not 2" % r.size)
	m.queue_free()
	await frames(2)


func _test_no_raids(level: String) -> void:
	var m: Node = await town_for_raids(level)
	var r: Dictionary = raid_outcome(m, 900.0)
	print("B %s: first raid at %.1f (never = -1)" % [level, r.first])
	check(r.first < 0.0, "%s never sends a raid in 900 s (%s)" % [level, str(r.first)])
	check(int(m.raids.faction_state.get("sent", 0)) == 0, "%s sends nothing at all" % level)
	m.queue_free()
	await frames(2)


func _test_start_screen_picks() -> void:
	BotsScript.set_level("intermediate")
	var m: Node = await new_main()
	if m.start_screen == null:
		m.show_start_screen()
		await frames(2)
	var s = m.start_screen
	check(s != null, "the start screen is up")
	if s == null:
		m.queue_free()
		return
	var ids: Array = MapCatalog.ids()
	var seen := {}
	var bot_seen := {}
	for _i in ids.size() + 1:
		seen[s.map_id] = true
		click_control(s.map_button)
	check(seen.size() == ids.size(), "the Map button cycles all %d maps (%d seen)" % [ids.size(), seen.size()])
	check(s.map_button.text.begins_with("Map: "), "it shows the real map name: %s" % s.map_button.text)
	var levels: Array = BotsScript.ids()
	for _i in levels.size() + 1:
		bot_seen[s.bot_id] = true
		click_control(s.bot_button)
	check(bot_seen.size() == levels.size(), "the Bot button cycles all %d levels (%d seen)" % [levels.size(), bot_seen.size()])
	# Pick a known pair and press Start: the map goes to main.new_game and the
	# level is in force.
	s.map_id = "glacier_teeth"
	s.bot_id = "beginner"
	var got := []
	s.on_new_game = func(id): got.append(id)
	BotsScript.set_level("intermediate")
	click_control(s.start_button)
	check(got == ["glacier_teeth"], "Start passes the chosen map (%s)" % str(got))
	check(BotsScript.current() == "beginner", "and the chosen bot level is in force (%s)" % BotsScript.current())
	m.queue_free()
	await frames(2)


## The in-game New game page (Esc > New game) must offer the same bot picker:
## changing it there is what the next game plays, and it disarms Start.
func _test_new_game_bot() -> void:
	BotsScript.set_level("intermediate")
	var m: Node = await new_main()
	m.open_menu()
	await frames(2)
	var menu = m.menu
	menu.show_new_game()
	await frames(2)
	check(menu.new_bot != null and menu.new_bot.is_visible_in_tree(), "the New game page has a Bot button")
	if menu.new_bot == null:
		m.queue_free()
		return
	check(menu.new_bot.text == "Bot: Intermediate", "it starts on the level in force (%s)" % menu.new_bot.text)
	var levels: Array = BotsScript.ids()
	var seen := {}
	for _i in levels.size():
		seen[BotsScript.current()] = true
		click_control(menu.new_bot)
	check(seen.size() == levels.size(), "it cycles all %d levels (%d seen)" % [levels.size(), seen.size()])
	check(BotsScript.current() == "intermediate", "a full cycle comes back to intermediate (%s)" % BotsScript.current())
	click_control(menu.new_bot)
	click_control(menu.new_start)
	check(menu.new_start.text == "Click to confirm", "Start still asks once")
	click_control(menu.new_bot)
	check(menu.new_start.text == "Start", "changing the bot level disarms Start again")
	check(menu.new_bot.text == "Bot: " + BotsScript.name_of(BotsScript.current()),
		"the label follows the level (%s)" % menu.new_bot.text)
	var vp := Rect2(Vector2.ZERO, Vector2(256, 256))
	check(vp.encloses(menu.panel.get_global_rect()), "the page still fits 256 px (%s)" % str(menu.panel.get_global_rect()))
	m.queue_free()
	await frames(2)
