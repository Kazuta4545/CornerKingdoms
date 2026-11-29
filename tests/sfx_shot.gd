extends SceneTree
## Screenshots of the impact effects at 1x (needs a window, not --headless):
##   godot --path . -s res://tests/sfx_shot.gd -- --out=C:/path/prefix
## Writes <prefix>_hit.png (melee hit: white flash + spark mid-fight),
## <prefix>_puff.png (death puff) and <prefix>_build.png (build dust).
## Animation is frozen (animate = false) right on the frame each effect
## starts, so the effect stays on screen for the capture.

var out := ""
var main: Node


func _initialize() -> void:
	_run.call_deferred()


func motion(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	root.push_input(e)


func shot(name: String) -> void:
	main.army.queue_redraw()
	main.impacts.queue_redraw()
	for _i in 3:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("%s_%s.png" % [out, name])
	print("saved %s_%s.png" % [out, name])


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	SettingsStore.default_path = "user://test_settings.cfg"
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var e: Economy = main.economy
	var cat: BuildingCatalog = main.catalog
	var army = main.army
	main.view.animate = false
	army.animate = false
	main.caves.set_process(false)
	e.try_place(cat.get_type("keep"), Vector2i(22, 18))
	for id in e.resources.ids:
		e.resources.stock[id] = 200.0
	main.toolbar.deselect()
	motion(Vector2(250, 150))

	# Fight at Mossy Hollow; stop on the first melee hit that lands.
	var cave: Dictionary = main.caves.get_cave("hollow")
	main.caves.tick(0.0)
	main.camera.jump_to(cave.center * 16 + Vector2(-24, 24))
	var foes: Array = army.enemies().filter(func(u): return u.cave == "hollow")
	var near: Vector2i = army.tile_of(foes[0]) + Vector2i(-2, 2)
	var squad: Array = army.spawn_party("melee", 3, near)
	var archers: Array = army.spawn_party("ranged", 3, near + Vector2i(-3, 1))
	army.order_attack(squad, foes[0])
	army.order_attack(archers, foes[0])
	var hit := [false]
	var on_hit := func(_t, _s, ranged, _d):
		if not ranged:
			hit[0] = true
	army.struck.connect(on_hit)
	for _i in 600:
		army.step(1.0 / 30.0)
		if hit[0]:
			break
	army.struck.disconnect(on_hit)
	main._on_soldiers_changed(0)
	await shot("hit")

	# Keep fighting until someone dies; show the puff one frame in (a bit bigger).
	var died := [false]
	var on_died := func(_u): died[0] = true
	army.unit_died.connect(on_died)
	for _i in 1200:
		army.step(1.0 / 30.0)
		if died[0]:
			break
	army.unit_died.disconnect(on_died)
	for u in army.units:   # no flashes in this one
		u.flash = 0
		u.kick_t = 0.0
	main.impacts.step(0.0)        # leaves frame 0 ...
	main.impacts.step(1.0 / 12.0) # ... for frame 1
	main.camera.offset = Vector2.ZERO
	main._on_soldiers_changed(0)
	await shot("puff")

	# Build dust: a House placed next to the Keep.
	main.camera.jump_to(Vector2(23.5, 19.5) * 16)
	main.impacts.effects.clear()
	e.try_place(cat.get_type("house"), Vector2i(19, 18))
	main.impacts.step(0.0)
	main.impacts.step(0.1)
	await shot("build")
	quit(0)
