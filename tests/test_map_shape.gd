extends "res://tests/test_base.gd"
## Every map of the New game list is on the 48 x 64 grid: taller than wide,
## its caves in the northern quarter (that is where the raid cave comes from),
## and it loads without a script error.
##   godot --headless --path . -s res://tests/test_map_shape.gd

const PATH := "user://test_map_shape.cfg"


## Catches script errors while the maps load (OS.add_logger, 4.5+).
class ErrorSpy:
	extends Logger
	var errors: Array = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == Logger.ERROR_TYPE_ERROR or error_type == Logger.ERROR_TYPE_SCRIPT:
			errors.append("%s:%d %s (%s)" % [file, line, code, rationale])


var _spy: ErrorSpy


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	_spy = ErrorSpy.new()
	OS.add_logger(_spy)
	var ids: Array = MapCatalog.ids()
	check(ids == ["meadow", "glacier_teeth", "ashfall_caldera"], "the New game maps: %s" % str(ids))
	for id in ids:
		await _test_map(id)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("map shape tests")


func _test_map(id: String) -> void:
	MapCatalog.pending_new = id
	var seen := _spy.errors.size()
	var main: Node = await new_main()
	var g: Vector2i = main.catalog.grid_size
	check(g.x == 48 and g.y == 64 and g.y > g.x, "%s: the grid is 48 x 64, taller than wide (%s)" % [id, str(g)])
	check(main.model.width == 48 and main.model.height == 64,
		"%s: the model is 48 x 64 (%d x %d)" % [id, main.model.width, main.model.height])
	check(main.map_id == id, "%s: it is the map that was asked for (%s)" % [id, main.map_id])
	check(not main.caves.caves.is_empty(), "%s: it has caves (%d)" % [id, main.caves.caves.size()])
	var south := []
	for c in main.caves.caves:
		if Vector2i(c.tile).y >= main.model.height / 4:
			south.append(c.tile)
	check(south.is_empty(), "%s: every cave is in the northern quarter (y < %d) %s" % [id, main.model.height / 4, str(south)])
	var errs: Array = _spy.errors.slice(seen)
	check(errs.is_empty(), "%s: it loads with no SCRIPT ERROR %s" % [id, str(errs)])
	main.free()
	await frames(2)
