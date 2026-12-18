extends "res://tests/test_base.gd"
## Dusk B-codecolours: every colour written in code is one of the 64 Dusk
## palette colours (alpha aside). tools/check_code_colours.py scans
## scripts/**/*.gd (Color("hex"), Color8, Color(r, g, b), Color.NAME and hex
## strings), lists every literal with file:line, and exits 0 only when each is
## a Dusk colour or an allowed pure white/black modulate/mask, or a file owned
## by another Dusk job (B-lights, C-ruins). scripts/dusk_colours.gd holds the
## palette by name in one place; its constants must match the Dusk .gpl.
## Run: godot --headless --path . -s res://tests/test_code_colours.gd

const DUSK_GPL := "res://assets/palette/corner_kingdoms_dusk.gpl"
const DUSK_SCRIPT := "res://scripts/dusk_colours.gd"


func _initialize() -> void:
	_test_tool()
	_test_constants()
	finish("code colour tests")


func _test_tool() -> void:
	print("check_code_colours (scripts/**/*.gd use only Dusk palette colours)")
	var out: Array = []
	var rc := -1
	var path := ProjectSettings.globalize_path("res://tools/check_code_colours.py")
	for exe in ["python", "python3", "py"]:
		out.clear()
		rc = OS.execute(exe, [path], out, true)
		if rc != -1:
			break
	var text := ""
	for line in out:
		text += str(line) + "\n"
	# only the summary and failures, not all 300 literal lines
	for line in out:
		var s := str(line).strip_edges()
		if s.begins_with("FAIL") or s.begins_with("colour literals") or s.begins_with("owned elsewhere") \
				or s.begins_with("allowed white") or s.begins_with("B-lights") or s.begins_with("C-ruins") \
				or s.begins_with("code colour check"):
			print("    ", s)
	check(rc == 0, "tools/check_code_colours.py exits 0 (%d)" % rc)
	check(text.contains("code colour check: PASS"), "check_code_colours prints PASS")
	check(text.contains("  ok   scripts/"), "it lists palette literals with file:line")
	# B-lights and C-ruins have merged and their colours are mapped (2026-12-18),
	# so nothing may be left on the "owned elsewhere" list any more.
	check(text.contains("owned elsewhere: 0"), "no colour is left owned by another job (owned elsewhere: 0)")
	check(text.contains("owned elsewhere: "), "owned-elsewhere literals are counted")


## The one place code colours are written: every constant named after a Dusk
## palette entry holds that entry's exact colour.
func _test_constants() -> void:
	print("scripts/dusk_colours.gd holds the Dusk palette by name")
	check(FileAccess.file_exists(DUSK_SCRIPT), "scripts/dusk_colours.gd exists")
	if not FileAccess.file_exists(DUSK_SCRIPT):
		return
	var gpl := {}
	for line in FileAccess.get_file_as_string(DUSK_GPL).split("\n"):
		var parts := line.split("\t")
		if parts.size() < 2:
			continue
		var rgb := parts[0].strip_edges().split(" ", false)
		if rgb.size() == 3 and rgb[0].is_valid_int():
			gpl[parts[1].strip_edges()] = Color8(int(rgb[0]), int(rgb[1]), int(rgb[2]))
	var script: Script = load(DUSK_SCRIPT)
	check(script != null, "scripts/dusk_colours.gd loads")
	if script == null:
		return
	var consts: Dictionary = script.get_script_constant_map()
	check(consts.size() >= 64, "it has the 64 palette constants (%d)" % consts.size())
	var bad: Array = []
	for n in consts:
		var key := str(n).to_lower()
		if not gpl.has(key):
			bad.append("%s (no palette entry)" % n)
		elif not (consts[n] is Color) or consts[n] != gpl[key]:
			bad.append("%s (want %s)" % [n, str(gpl[key])])
	check(bad.is_empty(), "every constant is its Dusk palette colour (%s)" % str(bad.slice(0, 4)))
