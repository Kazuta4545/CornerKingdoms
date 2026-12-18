extends "res://tests/test_base.gd"
## Dusk B-palette: the game's palette is the 64-colour Dusk palette ("Cold
## Hollow"). Checks the palette files (corner_kingdoms.gpl is the Dusk file,
## corner_kingdoms_old.gpl keeps the old 32 for the readability check), the
## swatch, and runs tools/check_palette.py over every sprite under
## assets/sprites (only the 64 colours, fully opaque).
## Run: godot --headless --path . -s res://tests/test_palette.gd

const GPL := "res://assets/palette/corner_kingdoms.gpl"
const DUSK := "res://assets/palette/corner_kingdoms_dusk.gpl"
const OLD := "res://assets/palette/corner_kingdoms_old.gpl"
const SWATCH := "res://assets/palette/corner_kingdoms.png"
const OUTLINE := Color8(26, 20, 32)
const OLD_NAMES := ["shadow", "green0", "green1", "green2", "green3", "green4", "green5",
	"brown0", "brown1", "brown2", "brown3", "brown4", "brown5", "red0", "red1", "red2", "red3",
	"grey0", "grey1", "grey2", "grey3", "grey4", "gold0", "gold1", "gold2", "gold3",
	"blue0", "blue1", "blue2", "white", "purple"]
const RAMPS := {"ember": 5, "cold": 4, "forest": 4, "fog": 3, "night": 3, "ice": 3,
	"curse": 3, "ash": 4, "carpet": 3}


func _initialize() -> void:
	_test_files()
	_test_swatch()
	_test_tool()
	finish("palette tests")


## name -> Color for the colour lines of a .gpl file.
func read_gpl(path: String) -> Dictionary:
	var out := {}
	if not FileAccess.file_exists(path):
		return out
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var parts := line.split("\t")
		if parts.size() < 2:
			continue
		var rgb := parts[0].strip_edges().split(" ", false)
		if rgb.size() != 3 or not rgb[0].is_valid_int():
			continue
		out[parts[1].strip_edges()] = Color8(int(rgb[0]), int(rgb[1]), int(rgb[2]))
	return out


func _line_count(path: String) -> int:
	var n := 0
	if not FileAccess.file_exists(path):
		return 0
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var parts := line.split("\t")
		if parts.size() >= 2 and parts[0].strip_edges().split(" ", false).size() == 3:
			n += 1
	return n


func _test_files() -> void:
	print("the 64-colour Dusk palette files")
	check(FileAccess.file_exists(GPL) and FileAccess.file_exists(DUSK), "the palette files exist")
	var cur := read_gpl(GPL)
	var dusk := read_gpl(DUSK)
	check(_line_count(GPL) == 64 and cur.size() == 64, "corner_kingdoms.gpl has 64 colours (%d)" % cur.size())
	check(_line_count(DUSK) == 64 and dusk.size() == 64, "corner_kingdoms_dusk.gpl has 64 colours (%d)" % dusk.size())
	check(cur == dusk, "corner_kingdoms.gpl is the Dusk palette (same names and colours)")
	var seen := {}
	var dup := 0
	for n in cur:
		if seen.has(cur[n]):
			dup += 1
		seen[cur[n]] = true
	check(dup == 0 and seen.size() == 64, "all 64 colours are unique (%d duplicates)" % dup)
	check(cur.get("outline") == OUTLINE, "the outline colour is unchanged (26, 20, 32)")
	var missing_old: Array = []
	for n in OLD_NAMES:
		if not cur.has(n):
			missing_old.append(n)
	check(missing_old.is_empty(), "the 32 old names are kept (%s)" % str(missing_old))
	var missing_ramps: Array = []
	var ramp_count := 0
	for ramp in RAMPS:
		for i in int(RAMPS[ramp]):
			ramp_count += 1
			if not cur.has("%s%d" % [ramp, i]):
				missing_ramps.append("%s%d" % [ramp, i])
	check(missing_ramps.is_empty() and ramp_count == 32,
		"the 32 new ramp colours are added (%d missing)" % missing_ramps.size())
	var old := read_gpl(OLD)
	check(FileAccess.file_exists(OLD) and _line_count(OLD) == 32 and old.size() == 32,
		"corner_kingdoms_old.gpl keeps the 32-colour old palette (%d)" % old.size())
	check(old.get("outline") == OUTLINE and old.get("green0") != cur.get("green0"),
		"the old palette is the old values with the same outline")


func _test_swatch() -> void:
	print("the palette swatch")
	var abs_path := ProjectSettings.globalize_path(SWATCH)
	var img := Image.new()
	var ok := ResourceLoader.exists(SWATCH) or FileAccess.file_exists(SWATCH)
	check(ok, "assets/palette/corner_kingdoms.png exists")
	if not ok:
		return
	var err := img.load(abs_path)
	check(err == OK and img.get_size() == Vector2i(8, 8), "the swatch is 8 x 8 (%s)" % str(img.get_size()))
	var cur := read_gpl(GPL)
	var names := cur.keys()
	var bad := 0
	if err == OK and img.get_size() == Vector2i(8, 8):
		for i in names.size():
			var c: Color = cur[names[i]]
			var px := img.get_pixel(i % 8, i / 8)
			if px.r8 != c.r8 or px.g8 != c.g8 or px.b8 != c.b8:
				bad += 1
	check(names.size() == 64 and bad == 0, "the swatch pixels are the 64 palette colours in order (%d off)" % bad)


func run_python(script: String, out: Array) -> int:
	var path := ProjectSettings.globalize_path("res://" + script)
	for exe in ["python", "python3", "py"]:
		out.clear()
		var rc := OS.execute(exe, [path], out, true)
		if rc != -1:
			return rc
	return -1


func _test_tool() -> void:
	print("check_palette (every sprite uses only the 64 colours)")
	var out: Array = []
	var rc := run_python("tools/check_palette.py", out)
	var text := "\n".join(out)
	for line in out:
		print("    ", str(line).strip_edges())
	check(rc == 0, "tools/check_palette.py exits 0 (%d)" % rc)
	check(text.contains("palette check: PASS"), "check_palette prints PASS")
