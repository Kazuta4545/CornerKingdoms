extends "res://tests/test_base.gd"
## Dusk B-palette: unit-versus-ground readability on the real sprites, the
## same rule as tools/palette_candidates.readability for candidate D:
##   day gap  >= max(0.11, min(today, 0.20) - 0.02)
##   night gap >= 0.05
## for every unit on every biome ground. Tools/check_readability.py reads the
## real sprites under assets/sprites and the palette files (the Dusk palette
## and corner_kingdoms_old.gpl for today's numbers) and exits 0 when every
## pair meets its bar.
## Run: godot --headless --path . -s res://tests/test_readability.gd

func _initialize() -> void:
	print("readability on the Dusk sprites")
	var out: Array = []
	var rc := -1
	var path := ProjectSettings.globalize_path("res://tools/check_readability.py")
	for exe in ["python", "python3", "py"]:
		out.clear()
		rc = OS.execute(exe, [path], out, true)
		if rc != -1:
			break
	var text := ""
	for line in out:
		text += str(line) + "\n"
		print("    ", str(line).strip_edges())
	check(rc == 0, "tools/check_readability.py exits 0 (%d)" % rc)
	check(text.contains("readability check: PASS"), "readability check prints PASS")
	check(text.contains("ok   every unit reads on every biome ground"), "every (unit, biome) pair meets the day and night bar")
	check(text.contains("ok   every unit and ground pixel is a Dusk palette colour"), "the sprites are in the Dusk palette")
	check(text.contains("ok   the night table is the readability night rule"), "the look's night table is the readability night rule")
	check(text.contains("ok   the day table is the dim day (L x 0.88, chroma x 0.78)"), "the look's day table is the dim day")
	check(text.contains("ok   every biome (data/biomes.json) has a grade"), "every biome has a P5 grade")
	finish("readability tests")
