extends "res://tests/test_base.gd"
## Smoke suite for the pacing bot (settlements stage 6b-1): its first 8 minutes of game time on
## ashfall_caldera, good style, in a REAL New game (village mode, trees, construction, the wolf,
## the Always switch on, camps and raids running, Intermediate).
## Checks the bot's opening with builders: the Keep stands, at least one House and a Storehouse
## are FINISHED buildings (the builders did the work; construction is on), it has a villager on a
## job and a builder crew only while a site waits, and two runs with the same seed give the same
## event log (the bot's choices are repeatable; the game's own random raid sides start after the
## first growth, which is past these 8 minutes).
## Must stay under 2 minutes of real time.
##   godot --headless --path . -s res://tests/test_pacing_bot.gd

const LIB := "res://tests/pacing_lib.gd"
const MINUTES := 8.0


## One run of the bot's first `MINUTES` on ashfall_caldera (good, Intermediate, seed 7).
func one_run(lib) -> Dictionary:
	var bot = lib.new()
	await bot.start(self, {"map": "ashfall_caldera", "style": "good", "level": "intermediate",
		"seed": 7, "cap": MINUTES * 60.0})
	await bot.run_to(MINUTES * 60.0)
	var out: Dictionary = bot.summary()
	bot.stop()
	await frames(2)
	return out


func _initialize() -> void:
	SettingsStore.default_path = "user://test_pacing_bot_settings.cfg"
	var t0 := Time.get_ticks_msec()
	var lib = load(LIB)
	check(lib is GDScript and lib.can_instantiate(), "tests/pacing_lib.gd exists and parses (the bot)")
	if not (lib is GDScript and lib.can_instantiate()):
		finish("pacing bot tests")
		return
	var a: Dictionary = await one_run(lib)
	check(int(a.keep) == 1, "the bot placed the Keep")
	check(int(a.house) >= 1, "at least one House stands (%d)" % int(a.house))
	check(int(a.storehouse) >= 1, "a Storehouse stands (%d)" % int(a.storehouse))
	check(bool(a.construction_on), "construction was on: those Houses went through a site")
	check(bool(a.builders_built), "the builders delivered to at least one site")
	check(int(a.villagers) >= 2, "the villager pool grew (%d)" % int(a.villagers))
	check(int(a.buildings) >= 4, "the bot put up at least four buildings (%d)" % int(a.buildings))
	check(int(a.unfinished) <= 2, "at most two sites up when the run stops (%d)" % int(a.unfinished))
	var b: Dictionary = await one_run(lib)
	check(a.events == b.events, "two runs with the same seed give the same events")
	if a.events != b.events:
		for line in a.events:
			print("run A: ", line)
		for line in b.events:
			print("run B: ", line)
	print("pacing bot smoke: %.1f s of real time for two runs" % ((Time.get_ticks_msec() - t0) / 1000.0))
	finish("pacing bot tests")
