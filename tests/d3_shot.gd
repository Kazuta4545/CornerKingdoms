extends "res://tests/test_base.gd"
## Polish D3 screenshots (a REAL window, not --headless):
##   godot --path . -s res://tests/d3_shot.gd [-- --out=C:/dir/]
## Desktop 256 x 256 and iPhone 13 portrait (256 x 497), by day and by night.
## Everything is frozen and stepped BY HAND so the picture catches the effect
## mid-motion:
##   *_ui.png       the placement ghost's tint (a house tool over free grass),
##                  a "+5 wood" float at the Woodcutter, the wood number popped
##                  (scaled + green) and the People panel half way through its
##                  fade / slide
##   *_thunk.png    a House just placed: the 2 px squash
##   *_tooltip.png  the toolbar tooltip half faded in, its button pressed 2 px
## Uses user://test_d3_shot.cfg, never the real settings.

const PATH := "user://test_d3_shot.cfg"
const Village := preload("res://scripts/village.gd")
const DayNight := preload("res://scripts/day_night.gd")
const UiAnim := preload("res://scripts/ui_anim.gd")
const OUT := "C:/Users/jamie/prompts/ck-polish/shots/d3/"

var out := OUT
var main: Node
var woodcutter := Vector2i(26, 40)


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
	DayNight.forced = 1
	main = await new_main()
	main.caves.set_process(false)
	main.raids.set_process(false)
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 900.0
	var k := Vector2i(22, 38)
	_place("keep", k)
	for step in [["house", Vector2i(19, 37)], ["house", Vector2i(19, 40)], ["farm", Vector2i(26, 37)],
			["storehouse", Vector2i(26, 43)], ["woodcutter", woodcutter], ["house", Vector2i(20, 43)]]:
		_place(step[0], step[1])
	await frames(10)
	main.camera.set_cam(Vector2i(16 * 16, 37 * 16))
	main.show_message("", 0.0)
	# Everything animated is ticked by hand so a shot catches it mid-motion.
	main.set_process(false)           # no economy tick: the pop's flash is not refreshed away
	main.world_fx.set_process(false)
	main.stock_label.set_process(false)
	main.toolbar.set_process(false)
	main.village.people_panel.set_process(false)
	main.view.animate = false
	# --- desktop 256 x 256
	root.size = Vector2i(256, 256)
	root.content_scale_size = Vector2i(256, 256)
	await frames(4)
	for phase in [["day", 180.0], ["night", 480.0]]:
		await phase_shots("desktop", str(phase[0]), float(phase[1]), Vector2i(256, 256))
	# --- iPhone 13 portrait (256 x 497), the phone deck
	var p = preload("res://scripts/phone_layout.gd").plan(Vector2i(1170, 1992), 3.0, true)
	root.size = Vector2i(256, p.height)
	root.content_scale_size = Vector2i(256, p.height)
	main.apply_phone_layout(p)
	await frames(6)
	for phase in [["day", 180.0], ["night", 480.0]]:
		await phase_shots("phone", str(phase[0]), float(phase[1]), Vector2i(256, p.height))
	main.free()
	Village.forced = -1
	DayNight.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	print("D3 shots written to ", out)
	quit()


func _place(type: String, at: Vector2i) -> void:
	var why: String = main.economy.try_place(main.catalog.get_type(type), at)
	if why != "":
		print("place %s at %s: %s" % [type, at, why])


func phase_shots(size_name: String, phase: String, t: float, canvas: Vector2i) -> void:
	main.day_night.load_time(t)
	await frames(2)
	var tag := "d3_%s_%s" % [size_name, phase]

	# --- UI shot: the ghost tint, a "+5 wood" float and the popped stock number
	_reset(canvas)
	main.toolbar.select_id("house")
	var free := _free_tile()
	motion(scr(Vector2(free) * 16.0 + Vector2(8, 8)))  # free grass inside the ring
	print("ghost tile ", free, " -> ", main.view.hover_reason())
	await frames(2)
	main.view.anim_time = 0.10                         # the bright half of the pulse
	main.world_fx.spawn("+5 wood", Vector2(woodcutter) * 16.0 + Vector2(16, -2))
	main.world_fx.tick(0.22)
	var eco: Economy = main.economy
	main.stock_label.refresh(eco)
	eco.resources.stock["wood"] = float(eco.resources.stock["wood"]) + 40.0
	main.stock_label.refresh(eco)
	var wood: Label = main.stock_label.amount_label("wood")
	await frames(2)
	UiAnim.step(wood, 0.08)                            # popped: ~1.15x, green
	print("pop: wood %s colour #%s scale %s animating %s" % [wood.text,
		wood.get_theme_color("font_color").to_html(false), str(wood.scale), str(UiAnim.animating(wood))])
	_save("%s_ui.png" % tag)

	# --- the People panel half way through its fade / slide
	_reset(canvas)
	var panel: Control = main.village.people_panel
	panel.place(canvas)
	panel.open()
	UiAnim.step(panel, 0.05)                           # ~40% through the fade
	await frames(2)
	_save("%s_panel.png" % tag)
	panel.close()
	UiAnim.step(panel, 0.3)

	# --- the placement squash: a House just put down
	_reset(canvas)
	var id: int = main.model.building_at(Vector2i(22, 44))
	if id == GridModel.NO_BUILDING:
		_place("house", Vector2i(22, 44))
		id = main.model.building_at(Vector2i(22, 44))
	main.world_fx.thunk(id)
	main.world_fx.tick(0.03)                           # 2 px cut, just started
	await frames(2)
	_save("%s_thunk.png" % tag)

	# --- the tooltip mid-fade + its button pressed 2 px (desktop only: the
	# phone's toolbar is the deck)
	if size_name == "desktop" and main.toolbar.visible:
		_reset(canvas)
		var b: Button = main.toolbar.demolish_button
		main.toolbar._show_lines(b, PackedStringArray(["[X] Demolish", "Click or drag on buildings", "to remove them"]))
		UiAnim.step(main.toolbar._info, 0.04)          # ~40% faded in
		UiAnim.wire(b)
		b.button_down.emit()                           # 2 px press-down
		await frames(2)
		_save("%s_tooltip.png" % tag)
		b.button_up.emit()
		main.toolbar._hide_info()
	# --- the other half of the pulse (dim), desktop day only: the pair shows it breathes
	if size_name == "desktop" and phase == "day":
		_reset(canvas)
		main.toolbar.select_id("house")
		motion(scr(Vector2(_free_tile()) * 16.0 + Vector2(8, 8)))
		await frames(2)
		main.view.anim_time = 0.35                     # the dim half
		await frames(2)
		_save("%s_ghost_dim.png" % tag)


## A tile a House may go on right now (the ghost shows the valid tint there).
func _free_tile() -> Vector2i:
	for dy in range(41, 50):
		for dx in range(19, 28):
			var c := Vector2i(dx, dy)
			if main.economy.check_place(main.catalog.get_type("house"), c) == "":
				return c
	return Vector2i(24, 44)


## Back to a clean frame: no tool, no panel, no tooltip, no live effects.
func _reset(canvas: Vector2i) -> void:
	for n in get_nodes_in_group("float_text"):
		n.free()                       # the "+0.8 Imp" left by a placement would cover ours
	main.toolbar.deselect()
	main.toolbar._hide_info()
	main.village.people_panel.close()
	main.world_fx.tick(2.0)
	main.view.clear_hover()
	motion(Vector2(250, 120))
	main.day_night._update_look()


func _save(file: String) -> void:
	var img: Image = root.get_texture().get_image()
	img.save_png(out + file)
	# A 3x nearest copy to read the small text by.
	var big := img.duplicate()
	big.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
	big.save_png(out + "3x_" + file)
	print("SHOT ", out + file)
