extends "res://tests/test_base.gd"
## Screenshots for the raids + biomes chat (needs a real window, NOT
## headless; keep the mouse off the game window). 1x, 256 x 256:
##   screenshots/biome_<biome>.png   one map per biome, Keep + a few buildings
##   screenshots/research_panel.png  Research panel with a tech under way
##   screenshots/map_picker.png      Esc > New game
##   screenshots/raid.png            raiders hitting a House (HP bar)
##   screenshots/keep_fell.png       the "Your Keep fell" page
##   godot --path . -s res://tests/biome_shot.gd
## Uses user://test_biome_shot.cfg, never the real settings.

const PATH := "user://test_biome_shot.cfg"
const MAPS := ["whispering_woods", "frostmere", "sunscar_dunes", "mirefen", "ashfall_caldera", "greycrag_pass",
	"saltwind_isles", "redrock_mesas", "amberleaf_vale", "heatherdown", "whitepan_flats"]


func shot(file: String) -> void:
	motion(Vector2(250, 120))
	await frames(4)
	root.get_texture().get_image().save_png("res://screenshots/" + file)
	print("SHOT ", file)


func town(map_id: String) -> Node:
	MapCatalog.pending_new = map_id
	var main: Node = await new_main()
	main.territory.bonus = 30.0
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.add(r, 2000)
	main.economy.base_population = 100
	var st: Array = main.map_data.start_camera_tile
	var k := Vector2i(int(st[0]) - 1, int(st[1]) - 1)
	main.economy.try_place(main.catalog.get_type("keep"), k)
	for p in [["house", Vector2i(-4, -1)], ["farm", Vector2i(4, -1)], ["storehouse", Vector2i(-2, 4)],
			["woodcutter", Vector2i(-1, 4)], ["research", Vector2i(4, 3)]]:
		main.economy.try_place(main.catalog.get_type(p[0]), k + p[1])
	main.camera.jump_to(Vector2(st[0] * 16 + 8, st[1] * 16 + 8) + Vector2(32, 16))
	return main


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	for id in MAPS:
		var main: Node = await town(id)
		await frames(10)
		await shot("biome_%s.png" % main.map_data.biome)
		if id == "greycrag_pass":
			main.camera.jump_to(Vector2(31 * 16, 19 * 16))
			await frames(4)
			await shot("objects_door.png")
		main.queue_free()
		await frames(3)
	# Research panel
	var m: Node = await town("meadow")
	m.research.complete("masonry")
	m.research.start("lookouts")
	m.research.tick(11.0)
	m.research_panel.open()
	await frames(6)
	await shot("research_panel.png")
	m.research_panel.close()
	# Raid on a House
	m.set_process(false)
	m.caves.set_process(false)
	clear_cave(m, "hollow")
	var cave: Dictionary = m.caves.get_cave("hollow")
	var u: Dictionary = m.army.spawn("melee", m.dungeons.mouth_of(cave) + Vector2i(0, 1))
	m.dungeons._go_down(u, cave)
	m.dungeons.show_view("")
	var w: Node2D = m.dungeons.worlds["hollow"]
	w.army.kill(w.army.get_unit(u.uid))
	m.raids.tick(8.5)
	var target: int = m.raids.raiders()[0].raid
	var t := 0
	while m.building_hp.hp_of(target) > m.building_hp.max_of(target) * 0.6 and t < 3000:
		m.army.step(0.05)
		m.building_hp.tick(0.05)
		t += 1
	m.building_hp.tick(0.05)
	m.building_hp.tick(0.05)   # let the hit flash end, so the HP bar shows on the normal sprite
	var info: Dictionary = m.model.get_building(target)
	m.camera.jump_to(Vector2(info.origin * 16) + Vector2(16, 16))
	await frames(4)
	await shot("raid.png")
	# Map picker
	m.open_menu()
	m.menu.show_new_game()
	m.menu.pick_map(4)
	await frames(4)
	await shot("map_picker.png")
	m.menu.close()
	# Keep fell
	m.building_hp.damage(m.territory.keep_id(), 9999)
	await frames(4)
	await shot("keep_fell.png")
	paused = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("biome shots")
