extends "res://tests/test_base.gd"
## Screenshots for Dusk B-fixes (needs a REAL window, not --headless):
##   godot --path . -s res://tests/dusk_fixes_shot.gd [-- --out=C:/dir/]
## Each run is a fresh Meadow game with village mode and trees on:
##   <prefix>_tree_before.png   a grown tree under the Demolish tool
##   <prefix>_tree_after.png    the same spot after the click: open ground
##   <prefix>_wall_refused.png  a living camp's wall clicked: the reason line
##   <prefix>_wall_removed.png  the same wall removed after the camp is won
## Prefixes: desktop_day, desktop_night (256 x 256) and phone_day, phone_night
## (iPhone 13 portrait, 256 x 497 canvas with the deck). Uses
## user://test_dusk_fixes_shot.cfg, never the real settings.

const PATH := "user://test_dusk_fixes_shot.cfg"
const Village := preload("res://scripts/village.gd")
const TreesScript := preload("res://scripts/trees.gd")
const DayNight := preload("res://scripts/day_night.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")
const Bots := preload("res://scripts/bots.gd")
const OUT := "C:/Users/jamie/prompts/ck-dusk/shots/fixes/"
const IPHONE_13 := [Vector2i(1170, 1992), 3.0]
const TREE := Vector2i(10, 44)

var out := OUT
var main: Node
var plan_phone: Dictionary = {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	if not out.ends_with("/"):
		out += "/"
	DirAccess.make_dir_recursive_absolute(out)
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Village.forced = 1
	TreesScript.forced = 1
	DayNight.forced = 1
	await run("desktop_day", 180.0, false)
	await run("desktop_night", 480.0, false)
	await run("phone_day", 180.0, true)
	await run("phone_night", 480.0, true)
	Village.forced = -1
	TreesScript.forced = -1
	DayNight.forced = -1
	MapCatalog.pending_new = ""
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	quit()


func run(prefix: String, time: float, phone: bool) -> void:
	MapCatalog.pending_new = "meadow"
	main = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.dungeons.set_process(false)
	main.toolbar.deselect()
	main.territory.bonus = 60.0
	main.economy.base_storage = -1.0
	for r in main.economy.resources.ids:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 5000.0
	main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 38))
	main.toolbar.deselect()
	main.town.camps.set_process(false)
	# The camp grows its base on its own clock (data/bots.json): six walls, supply.
	var c: Dictionary = main.town.camps.camps[0]
	var every: float = Bots.build_every()
	var guard := 0
	while c.get("built", []).size() < 7 and guard < 40:
		main.town.camps.tick(every + 1.0)
		guard += 1
	var tree_tile := TREE
	if main.town.trees.tree_at(tree_tile).is_empty():
		tree_tile = main.town.trees.grown()[0].tile
	var walls: Array = c.get("built", []).filter(func(p): return str(p.get("type", "")) == "wall")
	var wall_cell := Vector2i(walls[0].cell)
	if phone:
		plan_phone = PhoneLayout.plan(IPHONE_13[0], IPHONE_13[1], true)
		root.size = Vector2i(256, int(plan_phone.height))
		root.content_scale_size = Vector2i(256, int(plan_phone.height))
		main.apply_phone_layout(plan_phone)
		await frames(3)
	main.day_night.time = time
	main.day_night._update_look()
	await frames(2)
	# --- the tree: Demolish armed, the cursor on it, then the click ---
	main.view.set_demolish(true)
	await view_at(Vector2(tree_tile) * 16.0 + Vector2(8, 8))
	await shot("%s_tree_before.png" % prefix, tree_tile)
	main.view.hover_cell = tree_tile
	main.view._try_remove()
	await shot("%s_tree_after.png" % prefix, tree_tile)
	# --- the living camp's wall: refused, with its reason line ---
	await view_at(Vector2(wall_cell) * 16.0 + Vector2(8, 8))
	main.view.hover_cell = wall_cell
	main.view._try_remove()
	await shot("%s_wall_refused.png" % prefix, wall_cell)
	# --- the camp is won: the same wall goes ---
	for g in main.town.camps.guards(c).duplicate():
		main.army.kill(g)
	main.territory.bonus = 60.0
	main.toolbar.deselect()
	main.view.set_demolish(true)
	await view_at(Vector2(wall_cell) * 16.0 + Vector2(8, 8))
	main.view.hover_cell = wall_cell
	main.view._try_remove()
	await shot("%s_wall_removed.png" % prefix, wall_cell)
	print("SHOT %s tree=%s wall=%s won=%s wood=%.0f" % [prefix, str(tree_tile), str(wall_cell), str(c.won),
		main.economy.resources.get_amount("wood")])
	main.queue_free()
	await frames(2)
	main = null
	if phone:
		root.size = Vector2i(256, 256)
		root.content_scale_size = Vector2i(256, 256)


## Put `world` in the middle of the map view (desktop or phone portrait).
func view_at(world: Vector2) -> void:
	if plan_phone.is_empty():
		cam.set_cam(Vector2i((world - Vector2(128, 100)).round()))
	else:
		main.camera.jump_to(world)
	await frames(2)


## A shot with the cursor (the mouse moved clear of every panel) and the
## hover cell then put on `cell`, so the highlight shows on that tile.
func shot(file: String, cell: Vector2i) -> void:
	motion(Vector2(240, 120))
	await frames(1)
	main.view.hover_cell = cell
	main.view.queue_redraw()
	await frames(3)
	root.get_texture().get_image().save_png(out + file)
	print("SHOT ", out + file)
