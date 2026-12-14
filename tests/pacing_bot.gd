extends SceneTree
## The pacing bot's runner (settlements stage 6b-1): plays a REAL New game on one map, in one style,
## up to the map's 5th land expansion (or a cap), and prints the log, a table per land and
## "PACING: 5th expansion at MM:SS". The bot itself is tests/pacing_lib.gd (its play rules are
## listed at the top of that file); this file only parses the flags, runs it and prints.
##   godot --headless --path . -s res://tests/pacing_bot.gd [-- --style=good|cautious]
##        [-- --map=ashfall_caldera] [-- --level=intermediate] [-- --cap=<minutes>] [-- --seed=<n>]
## Exit code: 0 when the run finished (reached the 5th expansion or not), 1 when the bot was stuck
## (no building, no cave and no growth for 20 minutes of game time) - the STUCK line says where.

const LIB := "res://tests/pacing_lib.gd"
const CHUNK := 60.0   ## run in chunks of game time, so the 5th expansion ends it at once

var bot = null
var cfg := {"map": "ashfall_caldera", "style": "good", "level": "intermediate", "seed": 7,
	"cap": 180.0 * 60.0}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--style="):
			cfg.style = a.substr(8)
		elif a.begins_with("--map="):
			cfg.map = a.substr(6)
		elif a.begins_with("--level="):
			cfg.level = a.substr(8)
		elif a.begins_with("--seed="):
			cfg.seed = int(a.substr(7))
		elif a.begins_with("--cap="):
			cfg.cap = float(a.substr(6)) * 60.0
	SettingsStore.default_path = "user://test_pacing_bot_settings.cfg"
	var lib = load(LIB)
	if not (lib is GDScript and lib.can_instantiate()):
		print("SCRIPT ERROR: tests/pacing_lib.gd did not load")
		quit(1)
		return
	bot = lib.new()
	_run.call_deferred()


func _run() -> void:
	await bot.start(self, cfg)
	var chunk := 0
	while bot.t < float(cfg.cap) - 0.0001 and int(bot._land) < 5:
		await bot.run_to(minf(float(cfg.cap), bot.t + CHUNK))
		chunk += 1
		if chunk % 10 == 0:   # a line every 10 minutes of game time: the run is alive
			print("progress: %s of game time, land %d, %.0f s of wall clock" % [bot._clock(),
				int(bot._land), (Time.get_ticks_msec() - bot.real_start) / 1000.0])
		if bot.stuck:
			break
	bot.report()
	bot.stop()
	await process_frame
	await process_frame
	bot.restore_flags()
	quit(1 if bot.stuck else 0)
