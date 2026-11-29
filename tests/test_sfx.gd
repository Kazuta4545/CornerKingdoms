extends SceneTree
## Sound effects + impact animations, through the real main scene. Run:
##   godot --headless --path . -s res://tests/test_sfx.gd
## Headless runs use a dummy audio driver: nothing is heard, so these checks
## look at which sounds were ASKED for (sfx.requests), which really started
## (sfx.played), the voices, and the effect/shake state.

const SfxScript := preload("res://scripts/sfx.gd")
const ImpactsScript := preload("res://scripts/impacts.gd")

var _fails := 0
var _passes := 0
var cam: Camera2D


func check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
	else:
		_fails += 1
		print("FAIL: ", label)


func motion(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	root.push_input(e)


func button(idx: MouseButton, p: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = idx
	e.position = p
	e.global_position = p
	e.pressed = pressed
	root.push_input(e)


func click(idx: MouseButton, p: Vector2) -> void:
	motion(p)
	button(idx, p, true)
	button(idx, p, false)


func click_control(c: Control) -> void:
	click(MOUSE_BUTTON_LEFT, c.get_global_rect().get_center())


func key(k: Key) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.pressed = pressed
		root.push_input(e)


func tile(x: int, y: int) -> Vector2:
	return Vector2(x * 16 + 8, y * 16 + 8) - Vector2(cam.cam)


func frames(n: int) -> void:
	for _i in n:
		await process_frame


func new_main() -> Node:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(2)
	cam = main.camera
	return main


## Requests made since index `from`.
func since(main: Node, from: int) -> Array:
	return main.sfx.requests.slice(from)


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	var main := await new_main()
	test_files(main)
	var e: Economy = main.economy
	var cat: BuildingCatalog = main.catalog
	main.army.animate = false      # combat is driven by army.step() here
	main.view.animate = false
	main.caves.set_process(false)
	main.set_process(false)        # barracks.tick() by hand
	cam.set_cam(Vector2i(256, 216))
	var n: int = main.sfx.requests.size()
	check(e.try_place(cat.get_type("keep"), Vector2i(22, 18)) == "", "Keep placed")
	check(since(main, n) == ["build"], "placing the Keep asks for 'build' once (%s)" % [since(main, n)])
	for id in e.resources.ids:
		e.resources.stock[id] = 140.0
	await test_town_events(main)
	await test_combat_events(main)
	await test_cave_events(main)
	await test_ui_events(main)
	await test_impact_animations(main)
	await test_big_fight(main)
	await test_pause(main)
	await test_shake_setting(main)
	main.sfx.stop_all()
	await create_timer(0.2).timeout   # let the audio thread drop the stopped playbacks before quitting
	print("sfx tests: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)


func test_files(main: Node) -> void:
	var sfx = main.sfx
	check(SfxScript.SOUNDS.size() == 17, "17 sound keys")
	for k in SfxScript.SOUNDS:
		var path := "res://assets/sfx/%s.wav" % k
		var s = load(path) if ResourceLoader.exists(path) else null
		check(s is AudioStreamWAV, "%s.wav loads as AudioStreamWAV" % k)
		if s is AudioStreamWAV:
			var limit := 2.0 if k == "cave_cleared" else 1.5
			check(s.get_length() > 0.03 and s.get_length() < limit, "%s is short (%.2f s)" % [k, s.get_length()])
			check(not s.stereo and s.mix_rate == 44100, "%s is mono 44100 Hz" % k)
		check(sfx.streams.get(k) != null, "Sfx has %s loaded" % k)
	check(sfx.voices.size() == 16 and sfx.voices.all(func(p): return p.bus == "SFX"),
		"16 voices, every one on the SFX bus")
	# The SFX slider drives that bus, so it controls every sound.
	var idx := AudioServer.get_bus_index("SFX")
	main.menu.sfx_slider.value = 0
	check(AudioServer.is_bus_mute(idx), "SFX slider 0% mutes the SFX bus")
	main.menu.sfx_slider.value = 50
	check(not AudioServer.is_bus_mute(idx) and absf(AudioServer.get_bus_volume_db(idx) - linear_to_db(0.5)) < 0.01,
		"SFX slider 50% = -6 dB on the SFX bus")
	main.menu.sfx_slider.value = 80


func test_town_events(main: Node) -> void:
	var e: Economy = main.economy
	var cat: BuildingCatalog = main.catalog
	var sfx = main.sfx
	var fx = main.impacts
	var n: int = sfx.requests.size()
	var effects_before: int = fx.effects.size()
	check(e.try_place(cat.get_type("house"), Vector2i(19, 17)) == "", "House placed")
	check(since(main, n) == ["build"], "building placed -> 'build' once")
	check(sfx.played.back() == "build", "on screen, so it really starts")
	check(fx.effects.size() == effects_before + 2 and fx.effects.back().name == "builddust",
		"build dust starts in the same call (2 puffs for a 2x2)")
	check(e.try_place(cat.get_type("barracks"), Vector2i(26, 18)) == "", "Barracks placed")
	check(e.try_place(cat.get_type("road"), Vector2i(20, 21)) == "", "Road placed")
	n = sfx.requests.size()
	effects_before = fx.effects.size()
	check(e.try_remove(Vector2i(20, 21)) == "", "Road demolished")
	check(since(main, n) == ["demolish"], "demolish -> 'demolish' once (%s)" % [since(main, n)])
	check(fx.effects.size() > effects_before and fx.effects.back().name == "builddust", "demolish dust starts with it")

	# Not allowed: a House on top of the Keep (a real click through the view).
	main.toolbar.select_id("house")
	n = sfx.requests.size()
	click(MOUSE_BUTTON_LEFT, tile(23, 19))
	check(since(main, n) == ["blocked"], "blocked placement -> 'blocked' once (%s)" % [since(main, n)])
	main.toolbar.deselect()
	main.view.cancel_drag()

	# Party trained.
	var bid: int = main.model.building_at(Vector2i(26, 18))
	check(main.barracks.enqueue(bid, "melee") == "", "Melee party queued")
	n = sfx.requests.size()
	main.barracks.tick(11.0)
	check(since(main, n) == ["trained"], "party trained -> 'trained' once (%s)" % [since(main, n)])
	# Can't afford a party: the train button says no with 'blocked'.
	var food: float = e.resources.get_amount("food")
	e.resources.stock["food"] = 0.0
	n = sfx.requests.size()
	main._train(bid, "melee")
	check(since(main, n) == ["blocked"], "train refused -> 'blocked' once (%s)" % [since(main, n)])
	e.resources.stock["food"] = food
	for u in main.army.soldiers():
		main.army.kill(u)


func test_combat_events(main: Node) -> void:
	var army = main.army
	var sfx = main.sfx
	var fx = main.impacts
	cam.set_cam(Vector2i(33 * 16 - 128, 25 * 16 - 104))
	# Arrow: fire, fly, hit.
	var a: Dictionary = army.spawn("ranged", Vector2i(30, 27))
	var foe: Dictionary = army.spawn("burrowling", Vector2i(34, 27))
	a.scan = 999.0
	foe.scan = 999.0
	var n: int = sfx.requests.size()
	army._attack(a, foe)
	check(since(main, n) == ["arrow_fire"], "archer shot -> 'arrow_fire' once (%s)" % [since(main, n)])
	n = sfx.requests.size()
	var pos_before: Vector2 = foe.pos
	var tile_before: Vector2i = army.tile_of(foe)
	var steps := 0
	while not army.projectiles.is_empty() and steps < 120:
		army.step(1.0 / 60.0)
		steps += 1
		if foe.get("flash", 0) > 0:
			break
	check(since(main, n) == ["arrow_hit"], "arrow arrives -> 'arrow_hit' once (%s)" % [since(main, n)])
	check(foe.flash == ImpactsScript.FLASH_FRAMES and fx.effects.back().name == "hitdust",
		"arrow hit: target flashes white + hit dust, same call")
	check(foe.kick == Vector2i(1, 0) and foe.kick_t > 0.0, "1 px knockback away from the archer (%s)" % [foe.kick])
	check(foe.pos == pos_before and army.tile_of(foe) == tile_before, "knockback is visual only: position/tile unchanged")
	n = sfx.requests.size()
	army.kill(foe)
	check(since(main, n) == ["enemy_death"], "enemy dies -> 'enemy_death' once")
	check(fx.effects.back().name == "puff", "death puff starts with it")
	n = sfx.requests.size()
	army.kill(a)
	check(since(main, n) == ["soldier_death"], "soldier dies -> 'soldier_death' once")

	# Melee: one swing = one 'melee_hit'; a killing swing adds the death.
	var m: Dictionary = army.spawn("melee", Vector2i(30, 25))
	var foe2: Dictionary = army.spawn("burrowling", Vector2i(31, 26))
	m.scan = 999.0
	foe2.scan = 999.0
	n = sfx.requests.size()
	var frame := Engine.get_process_frames()
	army._attack(m, foe2)
	check(since(main, n) == ["melee_hit"], "melee swing -> 'melee_hit' once (%s)" % [since(main, n)])
	check(foe2.flash == ImpactsScript.FLASH_FRAMES and fx.effects.back().name == "spark" and fx.effects.back().fresh,
		"melee hit: flash + spark start in the same call as the sound")
	check(Engine.get_process_frames() == frame, "...on the same frame")
	check(foe2.kick == Vector2i(1, 1), "knockback points away from the attacker (diagonal: %s)" % [foe2.kick])
	foe2.hp = 1
	m.cooldown = 0.0
	n = sfx.requests.size()
	army._attack(m, foe2)
	check(since(main, n) == ["melee_hit", "enemy_death"], "killing swing -> hit then death (%s)" % [since(main, n)])
	army.kill(m)


func test_cave_events(main: Node) -> void:
	var caves = main.caves
	var army = main.army
	var sfx = main.sfx
	var e: Economy = main.economy
	var c: Dictionary = caves.caves[0]
	var deaths := 0
	var n: int = sfx.requests.size()
	while c.wave < c.waves.size():
		for u in army.enemies().filter(func(x): return x.cave == c.id):
			army.kill(u)
			deaths += 1
		var before: int = sfx.requests.size()
		caves.tick(caves.wave_delay + 0.1)
		check(since(main, before) == ["wave_start"], "wave %d appears -> 'wave_start' once" % c.wave)
	for u in army.enemies().filter(func(x): return x.cave == c.id):
		army.kill(u)
		deaths += 1
	e.resources.stock["stone"] = 0.0
	e.resources.stock["gold"] = 0.0
	var before: int = sfx.requests.size()
	caves.tick(0.1)
	check(c.cleared, "%s cleared" % c.name)
	check(since(main, before) == ["cave_cleared", "coins"], "cave cleared -> fanfare + coins, once each (%s)" % [since(main, before)])
	check(since(main, n).count("enemy_death") == deaths, "one death sound per enemy (%d)" % deaths)
	caves.tick(1.0)
	check(since(main, before).count("cave_cleared") == 1, "no second fanfare later")


func test_ui_events(main: Node) -> void:
	var sfx = main.sfx
	var tb = main.toolbar
	main.army.clear_selection()
	tb.deselect()
	main.close_barracks()
	await create_timer(0.8).timeout   # earlier sounds finish (this test runs much faster than real time)
	motion(Vector2(128, 100))
	var n: int = sfx.requests.size()
	click_control(tb.demolish_button)
	check(since(main, n).count("click") == 1, "toolbar button click -> 'click' once (%s)" % [since(main, n)])
	check(since(main, n).count("hover") == 1, "moving onto the button -> one quiet 'hover'")
	click_control(tb.demolish_button)   # tool off again
	motion(Vector2(128, 100))
	check(not tb.has_selection() and not main.view.demolish, "Demolish tool off again")

	n = sfx.requests.size()
	key(KEY_ESCAPE)
	check(main.menu.is_open() and since(main, n) == ["menu_open"], "Esc opens the menu -> 'menu_open' once (%s)" % [since(main, n)])
	await frames(2)   # let the panel lay out before clicking it
	n = sfx.requests.size()
	click_control(main.menu.settings_button)
	check(main.menu.on_settings_page() and since(main, n).count("click") == 1, "Settings button -> 'click' once (%s)" % [since(main, n)])
	await frames(2)
	n = sfx.requests.size()
	main.menu.sfx_slider.value = 75
	check(since(main, n) == ["slider_tick"], "slider step -> 'slider_tick' once (%s)" % [since(main, n)])
	check(sfx.played.back() == "slider_tick", "UI sounds still play while paused")
	main.menu.sfx_slider.value = 80
	var r: Rect2 = main.menu.panel.get_global_rect()
	check(Rect2(0, 0, 256, 256).encloses(r), "Settings panel with the new row still fits 256x256 (%s)" % r)
	click_control(main.menu.back_button)
	await frames(2)
	check(not main.menu.on_settings_page() and main.menu.is_open(), "Back -> menu page")
	n = sfx.requests.size()
	click_control(main.menu.resume_button)
	var heard: Array = since(main, n).filter(func(k): return k != "hover")   # moving onto it ticks softly
	check(not main.menu.is_open() and heard == ["menu_close"], "Resume -> 'menu_close' once, no extra click (%s)" % [since(main, n)])
	check(not paused, "game runs again")


func test_impact_animations(main: Node) -> void:
	var army = main.army
	var fx = main.impacts
	army.animate = true
	main.view.animate = true
	var m: Dictionary = army.spawn("melee", Vector2i(30, 25))
	var foe: Dictionary = army.spawn("burrowling", Vector2i(31, 25))
	m.scan = 999.0
	foe.scan = 999.0
	foe.cooldown = 99.0       # doesn't swing back during this test
	await frames(1)
	army._attack(m, foe)
	var spark: Dictionary = fx.effects.back()
	check(foe.flash == 2 and spark.name == "spark" and fx.frame_of(spark) == 0, "hit: flash on, spark frame 0")
	await frames(1)
	check(foe.flash == 1, "flash still on the next frame")
	await frames(1)
	check(foe.flash == 0, "flash off after 2 frames")
	check(foe.kick_t > 0.0, "knockback still showing (lasts ~0.1 s)")
	await create_timer(0.2).timeout
	check(foe.kick_t == 0.0, "knockback back to 0 within ~0.1 s")
	await create_timer(0.3).timeout
	check(not fx.effects.has(spark), "spark finished and removed")

	# Death: puff + 1 px shake, on whole pixels, camera logic untouched, UI fixed.
	var cam_pos: Vector2i = cam.cam
	var cam_position: Vector2 = cam.position
	var ui_rect: Rect2 = main.toolbar.get_global_rect()
	var hud_rect: Rect2 = main.hud.get_global_rect()
	army.kill(foe)
	var off: Vector2 = cam.offset
	check(off != Vector2.ZERO and absf(off.x) <= 1.0 and absf(off.y) <= 1.0 and off == off.round(),
		"death on screen: 1 px whole-pixel shake starts at once (%s)" % off)
	check(fx.effects.back().name == "puff", "death puff starts in the same call")
	var max_off := 0.0
	for _i in 6:
		await frames(1)
		max_off = maxf(max_off, maxf(absf(cam.offset.x), absf(cam.offset.y)))
		check(cam.offset == cam.offset.round(), "shake stays on whole pixels")
	check(max_off <= 1.0, "shake never goes past 1 px")
	check(cam.cam == cam_pos and cam.position == cam_position, "shake never moves the camera's cam/position")
	check(main.toolbar.get_global_rect() == ui_rect and main.hud.get_global_rect() == hud_rect, "UI stays fixed during the shake")
	await create_timer(0.25).timeout
	check(cam.offset == Vector2.ZERO, "shake over: offset back to 0")
	army.kill(m)
	check(cam.offset != Vector2.ZERO, "soldier death on screen shakes too")
	await create_timer(0.25).timeout

	# Frozen (view.animate = false, the tests' freeze switch): effects hold still, no shake.
	main.view.animate = false
	fx.spawn("puff", Vector2(cam.cam) + Vector2(100, 100))
	var p: Dictionary = fx.effects.back()
	fx.shake(0.3)
	await frames(5)
	check(p.age == 0.0 and cam.offset == Vector2.ZERO, "view.animate = false freezes effects and never shakes")
	main.view.animate = true
	await create_timer(0.5).timeout
	check(not fx.effects.has(p), "unfrozen: the puff plays out")
	army.animate = false
	main.view.animate = false


func test_big_fight(main: Node) -> void:
	var army = main.army
	var sfx = main.sfx
	cam.set_cam(Vector2i(33 * 16 - 128, 25 * 16 - 104))
	var mine: Array = []
	for t in army.free_tiles_near(Vector2i(31, 25), 16):
		mine.append(army.spawn("melee" if mine.size() % 3 != 2 else "ranged", t))
	var foes: Array = []
	for t in army.free_tiles_near(Vector2i(36, 25), 16):
		foes.append(army.spawn("burrowling", t))
	for i in mine.size():
		army.order_attack([mine[i]], foes[i % foes.size()])
	var n: int = sfx.requests.size()
	var p0: int = sfx.played.size()
	var worst := {}
	var worst_total := 0
	var worst_world := 0
	var worst_frame := 0
	for _i in 900:
		var before: int = sfx.played.size()
		army.step(1.0 / 30.0)
		var started: Array = sfx.played.slice(before)
		for k in SfxScript.SOUNDS:
			worst[k] = maxi(int(worst.get(k, 0)), sfx.playing_count(k))
			worst_frame = maxi(worst_frame, started.count(k))
		worst_total = maxi(worst_total, sfx.playing_count())
		var world := 0
		for i in SfxScript.WORLD_VOICES:
			if sfx.voices[i].playing:
				world += 1
		worst_world = maxi(worst_world, world)
		await process_frame
		if army.enemies().filter(func(u): return u.cave == "").is_empty() or army.soldiers().is_empty():
			break
	var asked: int = sfx.requests.size() - n
	var started_n: int = sfx.played.size() - p0
	check(asked > 40, "big fight asked for many sounds (%d)" % asked)
	check(started_n > 0 and started_n < asked, "some started (%d), the rest were skipped by the limits" % started_n)
	var ok := true
	for k in worst:
		if worst[k] > int(SfxScript.SOUNDS[k].limit):
			ok = false
			print("  over limit: %s %d > %d" % [k, worst[k], SfxScript.SOUNDS[k].limit])
	check(ok, "per-sound voice limits held (peaks %s)" % [worst.keys().filter(func(k): return worst[k] > 0).map(func(k): return "%s=%d" % [k, worst[k]])])
	check(worst_world <= SfxScript.WORLD_VOICES and worst_total <= SfxScript.WORLD_VOICES + SfxScript.UI_VOICES,
		"pool held: max %d world voices, %d total" % [worst_world, worst_total])
	check(worst_frame <= SfxScript.PER_FRAME, "at most %d starts of one sound per frame (%d)" % [SfxScript.PER_FRAME, worst_frame])
	for u in army.units.duplicate():
		if u.cave == "":
			army.kill(u)


func test_pause(main: Node) -> void:
	var army = main.army
	var sfx = main.sfx
	var fx = main.impacts
	army.animate = true
	main.view.animate = true
	await create_timer(0.3).timeout   # let the fight's shake end
	var m: Dictionary = army.spawn("melee", Vector2i(30, 25))
	var foe: Dictionary = army.spawn("burrowling", Vector2i(31, 25))
	m.scan = 999.0
	foe.scan = 999.0
	foe.cooldown = 99.0
	await frames(1)
	army._attack(m, foe)
	await frames(1)
	main.open_menu()
	await frames(1)
	var spark: Dictionary = fx.effects.back()
	var age: float = spark.age
	var flash: int = foe.flash
	var kick_t: float = foe.kick_t
	var off: Vector2 = cam.offset
	var played: int = sfx.played.size()
	var on_screen: Vector2 = Vector2(cam.cam) + Vector2(100, 100)
	check(not sfx.play("melee_hit", on_screen), "paused: a world sound is refused")
	var n: int = sfx.requests.size()
	army.kill(m)
	check(since(main, n) == ["soldier_death"] and sfx.played.size() == played,
		"paused: the event still asks, but nothing new plays")
	check(cam.offset == off, "paused: no shake starts")
	await frames(20)
	check(spark.age == age and foe.flash == flash and foe.kick_t == kick_t, "paused: effects, flash and knockback freeze")
	check(sfx.play("click"), "paused: UI sounds (menu clicks) still play")
	for i in SfxScript.WORLD_VOICES + SfxScript.UI_VOICES:   # fill every voice...
		sfx.voices[i].stream = sfx.streams["wave_start"]
		sfx.voices[i].play()
	await frames(1)
	check(sfx.playing_count() == sfx.voices.size() and sfx.play("menu_close"), "...even with every voice busy (oldest UI sound gives way)")
	sfx.stop_all()
	main.menu.close()
	await create_timer(0.3).timeout
	check(not fx.effects.has(spark) and foe.flash == 0 and foe.kick_t == 0.0, "resumed: everything plays out")
	army.kill(foe)
	await create_timer(0.3).timeout
	army.animate = false
	main.view.animate = false


func test_shake_setting(main: Node) -> void:
	var fx = main.impacts
	var settings: SettingsStore = main.settings
	var path := "user://test_sfx_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var fresh := SettingsStore.new(path)
	check(fresh.screen_shake, "Screen shake defaults to on")
	fresh.screen_shake = false
	fresh.save()
	var again := SettingsStore.new(path)
	again.load_file()
	check(not again.screen_shake, "Screen shake off is saved and loaded back")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	settings.screen_shake = true
	main.open_menu()
	main.menu.show_settings()
	await frames(2)
	check(main.menu.shake_button.text == "On", "Settings page shows 'Screen shake  On'")
	click_control(main.menu.shake_button)
	check(not settings.screen_shake and main.menu.shake_button.text == "Off", "clicking it turns shake off")
	var saved := SettingsStore.new(settings.path)
	saved.load_file()
	check(not saved.screen_shake, "...and it's saved at once")
	main.menu.close()
	main.army.animate = true
	main.view.animate = true
	await frames(1)
	fx.shake(0.3)
	check(cam.offset == Vector2.ZERO, "shake off: deaths/clears don't shake")
	main.open_menu()
	main.menu.show_settings()
	await frames(2)
	click_control(main.menu.shake_button)
	check(settings.screen_shake and main.menu.shake_button.text == "On", "clicking again turns it back on")
	main.menu.close()
	await frames(1)
	fx.shake(0.3)
	check(cam.offset != Vector2.ZERO, "shake on: it shakes")
	settings.screen_shake = false
	fx.step(0.01)
	check(cam.offset == Vector2.ZERO, "turning it off mid-shake stops it at once")
	settings.screen_shake = true
	settings.save()
	main.army.animate = false
	main.view.animate = false
