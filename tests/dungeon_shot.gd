extends SceneTree
## Dungeon screenshots from the real game (needs a window, 1x):
##   godot --path . -s res://tests/dungeon_shot.gd -- --out=C:/path/prefix
## Plays a scripted run of the Hollow Crypt with a party of 6 and saves:
##   <prefix>_entrance.png   cleared cave, party selected, hover hint
##   <prefix>_lit.png        the party inside: torches, glows, blood, stair
##   <prefix>_bolt.png       a mage bolt in flight
##   <prefix>_door.png       the door cracked under attack
##   <prefix>_door_break.png the moment it breaks (dust)
##   <prefix>_cleave.png     the boss winding up (red warning tiles)
##   <prefix>_reward.png     boss dead, reward message
##   <prefix>_minimap.png    (same moment) for the dungeon minimap
## The script heals the party now and then so every moment gets reached;
## it is a camera, not a balance test (see test_dungeon.gd for that).

var out := ""
var main: Node
var w: Node2D


func _initialize() -> void:
	_run.call_deferred()


func shot(tag: String) -> void:
	for _i in 2:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("%s_%s.png" % [out, tag])
	print("saved %s_%s.png" % [out, tag])


func frames(n: int) -> void:
	for _i in n:
		await process_frame


func click_world(world: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var p: Vector2 = world - Vector2(main.camera.cam)
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.position = p
		e.global_position = p
		e.pressed = pressed
		Input.parse_input_event(e)
		await process_frame


func hover_world(world: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = world - Vector2(main.camera.cam)
	e.global_position = e.position
	Input.parse_input_event(e)
	await process_frame


func heal_party() -> void:
	for u in w.army.soldiers():
		u.hp = u.max_hp


func center_on(p: Vector2) -> void:
	main.camera.jump_to(p)


## Wait (game running at time_scale) until `cond` is true; false on timeout.
func wait_for(cond: Callable, seconds: float, heal := true) -> bool:
	var t := 0.0
	while t < seconds:
		if cond.call():
			return true
		await process_frame
		t += 1.0 / 60.0
		if heal and int(t * 60) % 30 == 0:
			heal_party()
	return cond.call()


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	SettingsStore.default_path = "user://test_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsStore.default_path))
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(3)
	root.position = DisplayServer.screen_get_usable_rect(0).position + Vector2i(8, 8)
	var e: Economy = main.economy
	for id in e.resources.ids:
		e.resources.stock[id] = 20.0
	e.try_place(main.catalog.get_type("keep"), Vector2i(22, 18))
	main.territory.bonus = 99.0
	main.territory._dirty = true
	var cave: Dictionary = main.caves.get_cave("hollow")
	while not cave.cleared:
		for u in main.army.enemies().filter(func(x): return x.cave == "hollow"):
			main.army.kill(u)
		main.caves.tick(10.0)
	await frames(2)
	var near: Vector2i = cave.tile + Vector2i(-1, 4)
	main.army.spawn_party("melee", 3, near)
	main.army.spawn_party("ranged", 3, near)
	main.army._select(main.army.soldiers(), false)
	main._message_left = 0.0
	center_on(Vector2(cave.tile * 16) + Vector2(0, 40))
	await frames(2)
	await hover_world(Vector2(cave.tile * 16) + Vector2(16, 16))
	await frames(3)
	await shot("entrance")

	await click_world(Vector2(cave.tile * 16) + Vector2(16, 16), MOUSE_BUTTON_RIGHT)
	Engine.time_scale = 3.0
	w = main.dungeons.worlds.get("hollow")
	var entered := await wait_for(func(): return w != null and w.soldier_count() == 6 and main.dungeons.viewing == "hollow", 20.0)
	Engine.time_scale = 1.0
	if not entered:
		print("FAIL: the party did not enter the cleared cave (entering is a right click)")
		quit(1)
	await hover_world(Vector2(-100, -100))
	await frames(20)
	await shot("lit")

	# March to the first mage room; catch a bolt in flight.
	Engine.time_scale = 2.0
	w.army.order_move(w.army.soldiers(), Vector2i(12, 4))
	var ok := await wait_for(func(): return w.army.projectiles.any(func(p): return p.sprite == "bolt"), 40.0)
	Engine.time_scale = 1.0
	if ok:
		var b: Dictionary = w.army.projectiles.filter(func(p): return p.sprite == "bolt")[0]
		center_on(b.pos)
		await frames(1)
		await shot("bolt")
	# Clear every non-boss enemy (fights run for real, healed now and then).
	Engine.time_scale = 3.0
	for _round in 12:
		var foes: Array = w.army.enemies().filter(func(u): return not u.get("static", false) and u.uid != w.boss_uid)
		if foes.is_empty():
			break
		w.army.order_attack(w.army.soldiers(), foes[0])
		await wait_for(func(): return not w.army.is_alive(foes[0].uid), 30.0)
	# Break the door.
	var door: Dictionary = w.army.get_unit(w.door_uid)
	w.army.order_attack(w.army.soldiers(), door)
	await wait_for(func(): return door.hp * 2 <= door.max_hp, 40.0)
	Engine.time_scale = 1.0
	center_on(Vector2(w.door_tile * 16) + Vector2(8, 8))
	await frames(1)
	await shot("door")
	Engine.time_scale = 1.0
	await wait_for(func(): return w.door_open, 30.0)
	await frames(2)
	await shot("door_break")
	# Fight the boss: the Shieldmen walk in first; catch the wind-up.
	Engine.time_scale = 2.0
	var boss: Dictionary = w.army.get_unit(w.boss_uid)
	var melee: Array = w.army.soldiers().filter(func(u): return u.kind == "melee")
	w.army.order_move(melee, w.boss_tile + Vector2i(-2, 0))
	await wait_for(func(): return boss.get("windup", 0.0) > 0.0 and boss.windup < 0.6, 40.0)
	Engine.time_scale = 1.0
	center_on(boss.pos)
	await frames(1)
	await shot("cleave")
	Engine.time_scale = 3.0
	await wait_for(func():
		if w.army.is_alive(boss.uid) and w.army.soldiers().all(func(u): return u.order != "attack"):
			w.army.order_attack(w.army.soldiers(), boss)
		return w.boss_dead, 60.0)
	Engine.time_scale = 1.0
	await frames(30)
	await shot("reward")
	print("level now %d, status: %s" % [w.level, main.toolbar._status.text])
	Engine.time_scale = 1.0
	quit(0)
