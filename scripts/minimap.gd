extends Control
## Small map of the whole 48 x 40 tile world, 1 pixel per tile, inside a 2 px
## frame (ui/minimap_frame.png). Shows ground (lighter green inside your
## influence), lakes, buildings, caves, soldiers (white, gold when selected),
## enemies (red) and the camera's view as a white rectangle.
## Left click or drag on it moves the camera there (camera.jump_to).

const BORDER := 2
const C_NEUTRAL := Color("cc9b5a")   ## palette brown4: camp guards
const UI_DIR := "res://assets/sprites/ui/"
const C_GRASS := Color("3e6f38")
const C_INSIDE := Color("5a8a3c")
const C_WATER := Color("3f66a3")
const C_CAVE := Color("393a48")
const C_CAVE_CLEAR := Color("aeaeb0")
const C_BUILDING := Color("cc9b5a")
const C_ROAD := Color("7e522d")
const C_KEEP := Color("f4efe2")
const C_BARRACKS := Color("b54838")
const C_SOLDIER := Color("f4efe2")
const C_SELECTED := Color("f6e49a")
const C_ENEMY := Color("d9714a")
const C_VIEW := Color("f4efe2")
const C_FILL := Color("1a1420")

var model: GridModel
var catalog: BuildingCatalog
var territory: Territory
var army: Node2D
var caves: Node2D
var camera: Camera2D
var _img: Image
var _tex: ImageTexture
var _frame: StyleBoxTexture
var _dirty := true
## Pixels per tile: 1 for the town; a dungeon (24 x 20) uses 2 so the minimap
## keeps its size. `color_fn` (tile -> Color) replaces tile_color() for it.
var px_per_tile := 1
## Biome colours (data/biomes.json "minimap"); meadow = the constants above.
var c_grass := C_GRASS
var c_inside := C_INSIDE
var c_water := C_WATER
var c_rock := Color("595b68")
const C_OBJECT := Color("a5703c")
var color_fn: Callable = Callable()
## raids.gd (town only): raiders blink gold/red; with the Lookouts tech a cave
## whose raid is counting down blinks too.
var raids: Node
const C_RAID := Color("f6e49a")


func setup(p_model: GridModel, p_catalog: BuildingCatalog, p_territory: Territory,
		p_army: Node2D, p_caves: Node2D, p_camera: Camera2D) -> void:
	model = p_model
	catalog = p_catalog
	territory = p_territory
	army = p_army
	caves = p_caves
	camera = p_camera
	custom_minimum_size = Vector2(model.width + BORDER * 2, model.height + BORDER * 2)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	_img = Image.create(model.width, model.height, false, Image.FORMAT_RGBA8)
	_tex = ImageTexture.create_from_image(_img)
	if ResourceLoader.exists(UI_DIR + "minimap_frame.png"):
		_frame = StyleBoxTexture.new()
		_frame.texture = load(UI_DIR + "minimap_frame.png")
		_frame.set_texture_margin_all(BORDER)
	model.building_placed.connect(func(_id): _dirty = true)
	model.building_removed.connect(func(_id, _info): _dirty = true)
	if caves.has_signal("cave_cleared"):
		caves.cave_cleared.connect(func(_c, _p): _dirty = true)


## Show another world (a dungeon) or, with the town's own model/army and
## scale 1, the town again.
func set_world(p_model: GridModel, p_army: Node2D, scale: int, p_color_fn: Callable) -> void:
	model = p_model
	army = p_army
	px_per_tile = scale
	color_fn = p_color_fn
	_img = Image.create(model.width, model.height, false, Image.FORMAT_RGBA8)
	_tex = ImageTexture.create_from_image(_img)
	_dirty = true
	queue_redraw()


## Show another city (Settlements): its model, influence, army, caves, raids.
func set_town(p_model: GridModel, p_territory: Territory, p_army: Node2D, p_caves: Node2D,
		p_raids: Node, colours: Dictionary) -> void:
	territory = p_territory
	caves = p_caves
	raids = p_raids
	if not p_model.building_placed.is_connected(_on_town_changed):
		p_model.building_placed.connect(_on_town_changed)
		p_model.building_removed.connect(_on_town_removed)
	if caves.has_signal("cave_cleared") and not caves.cave_cleared.is_connected(_on_town_removed):
		caves.cave_cleared.connect(_on_town_removed)
	set_biome(colours)
	set_world(p_model, p_army, 1, Callable())


func _on_town_changed(_id) -> void:
	_dirty = true


func _on_town_removed(_a, _b) -> void:
	_dirty = true


## Ground / inside / liquid / rock colours for the map's biome.
func set_biome(colours: Dictionary) -> void:
	c_grass = Color(str(colours.get("ground", C_GRASS.to_html(false))))
	c_inside = Color(str(colours.get("inside", C_INSIDE.to_html(false))))
	c_water = Color(str(colours.get("liquid", C_WATER.to_html(false))))
	c_rock = Color(str(colours.get("rock", c_rock.to_html(false))))
	_dirty = true


func mark_dirty() -> void:
	_dirty = true


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _dirty:
		_refresh_terrain()
	queue_redraw()


## Colour of tile `c` on the minimap (also used by tests).
func tile_color(c: Vector2i) -> Color:
	var kind := model.terrain_at(c)
	if kind == "water":
		return c_water
	if kind == "rock":
		return c_rock
	if kind == "object":
		return C_OBJECT
	if kind == "cave":
		for cave in caves.caves:
			if Rect2i(cave.tile, Vector2i(2, 2)).has_point(c):
				return C_CAVE_CLEAR if cave.cleared else C_CAVE
		return C_CAVE
	var id := model.building_at(c)
	if id != GridModel.NO_BUILDING:
		var t := catalog.get_type(model.get_building(id).type)
		if t.get("keep", false):
			return C_KEEP
		if t.has("trains"):
			return C_BARRACKS
		if t.has("walk_cost"):
			return C_ROAD
		if t.get("underlay", "") == "water":
			return C_WATER
		return C_BUILDING
	return c_inside if territory and territory.is_inside(c) else c_grass


func _refresh_terrain() -> void:
	for y in model.height:
		for x in model.width:
			_img.set_pixel(x, y, color_fn.call(Vector2i(x, y)) if color_fn.is_valid() else tile_color(Vector2i(x, y)))
	_tex.update(_img)
	_dirty = false


## Camera view in minimap pixels (whole pixels).
func view_rect() -> Rect2i:
	var tiles: Vector2 = Vector2(camera.view_size.x, camera.view_size.y - camera.bottom_margin) / 16.0
	var k := px_per_tile
	return Rect2i(Vector2i(BORDER, BORDER) + camera.cam * k / 16, Vector2i((tiles * k).round()))


## World pixel that minimap point `local` stands for.
func local_to_world(local: Vector2) -> Vector2:
	var t := ((local - Vector2(BORDER, BORDER)) / px_per_tile).floor()
	t = t.clamp(Vector2.ZERO, Vector2(model.width - 1, model.height - 1))
	return t * 16.0 + Vector2(8, 8)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		camera.jump_to(local_to_world(event.position))
		accept_event()
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		camera.jump_to(local_to_world(event.position))
		accept_event()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	if _frame:
		draw_style_box(_frame, r)
	else:
		draw_rect(r, C_FILL)
	var k := px_per_tile
	if k == 1:
		draw_texture(_tex, Vector2(BORDER, BORDER))
	else:
		draw_texture_rect(_tex, Rect2(Vector2(BORDER, BORDER), Vector2(model.width, model.height) * k), false)
	var blink := int(Time.get_ticks_msec() / 250) % 2 == 0
	for u in army.units:
		if u.get("static", false):
			continue
		var t: Vector2i = army.tile_of(u)
		var col := C_ENEMY
		if u.side == "player":
			col = C_SELECTED if u.selected else C_SOLDIER
		elif u.side == "neutral":
			col = C_NEUTRAL   # camp guards (village mode)
		if u.has("raid") and k == 1:
			# raiders: a blinking 2x2 mark so they stand out from cave enemies
			draw_rect(Rect2(Vector2(t) + Vector2(BORDER - 1, BORDER - 1), Vector2(2, 2)), C_RAID if blink else C_ENEMY)
			continue
		draw_rect(Rect2(Vector2(t * k) + Vector2(BORDER, BORDER), Vector2.ONE * k), col)
	if raids and k == 1 and raids.lookouts and blink:
		for p in raids.pending:
			var c: Dictionary = caves.get_cave(str(p.cave))
			if not c.is_empty():
				draw_rect(Rect2(Vector2(c.tile) + Vector2(BORDER - 1, BORDER - 1), Vector2(4, 4)), C_RAID, false, 1.0)
	var v := view_rect()
	draw_rect(Rect2(v.position.x, v.position.y, v.size.x, 1), C_VIEW)
	draw_rect(Rect2(v.position.x, v.end.y - 1, v.size.x, 1), C_VIEW)
	draw_rect(Rect2(v.position.x, v.position.y, 1, v.size.y), C_VIEW)
	draw_rect(Rect2(v.end.x - 1, v.position.y, 1, v.size.y), C_VIEW)
