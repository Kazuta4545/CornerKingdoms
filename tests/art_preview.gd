extends SceneTree
## Shows sprites on grass in a 256 x 256 window and saves screenshots at 1x
## (the 256 px viewport) and 2x (the real 512 px window, read from the screen).
## Needs a window, not --headless.
##   godot --path . -s res://tests/art_preview.gd -- --out=C:/path/prefix [--only=farm]
## Writes <prefix>_1x.png and <prefix>_2x.png.

const SPRITES := "res://assets/sprites/"


func _initialize() -> void:
	var out := ""
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--only="):
			only = a.substr(7)
	_run.call_deferred(out, only)


func _run(out: String, only: String) -> void:
	var root_node := Node2D.new()
	root.add_child(root_node)

	# Grass background from the terrain tiles if present, else a flat colour.
	var tiles: Array[Texture2D] = []
	for i in range(1, 6):
		var p := SPRITES + "terrain/grass_%d.png" % i
		if ResourceLoader.exists(p):
			tiles.append(load(p))
	if tiles.is_empty():
		var bg := ColorRect.new()
		bg.color = Color("5a8a3c")
		bg.size = Vector2(256, 256)
		root_node.add_child(bg)
	else:
		for y in 16:
			for x in 16:
				var s := Sprite2D.new()
				s.centered = false
				s.texture = tiles[(x * 7 + y * 13 + x * y) % tiles.size()]
				s.position = Vector2(x * 16, y * 16)
				root_node.add_child(s)

	# Buildings in a row, each at 1x.
	var names := ["farm", "house", "storehouse", "woodcutter", "quarry", "market"]
	var pos := Vector2(16, 16)
	for n in names:
		if only != "" and n != only:
			continue
		var p := SPRITES + "buildings/%s.png" % n
		if not ResourceLoader.exists(p):
			continue
		var s := Sprite2D.new()
		s.centered = false
		s.texture = load(p)
		s.position = pos
		root_node.add_child(s)
		pos.x += s.texture.get_width() + 16
		if pos.x > 200:
			pos = Vector2(16, pos.y + 48)

	for _i in 3:
		await RenderingServer.frame_post_draw
	if out != "":
		root.get_texture().get_image().save_png(out + "_1x.png")
		var win := root
		win.size = Vector2i(512, 512)
		win.position = DisplayServer.screen_get_usable_rect().end - win.size
		for _i in 10:
			await RenderingServer.frame_post_draw
		var grab := DisplayServer.screen_get_image_rect(Rect2i(win.position, win.size))
		if grab:
			grab.save_png(out + "_2x.png")
		print("saved ", out, "_1x.png and _2x.png  window=", win.size)
	quit()
