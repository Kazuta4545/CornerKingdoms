extends Control
## Small map of the whole world inside a 2 px frame (ui/minimap_frame.png):
## a 48 x 40 pixel box (fixed HUD size; the 48 x 64 map is fitted into it). Shows ground
## (lighter green inside your influence), lakes, buildings, caves, soldiers
## (white, gold when selected), enemies (red) and the camera's view as a white
## rectangle. Left click or drag on it moves the camera there (camera.jump_to).
##
## Map growth (map_growth.gd): the box keeps its size and the whole land is
## shown in it, `tiles_per_px` tiles per pixel (1.5, 2, ... 3.5). A pixel then
## shows the most important thing among its tiles (the Keep, a Barracks, a
## building, a Road, a cave, an object, water or rock before land), so
## buildings and caves never disappear. Only the part of the picture around
## a change is redrawn (a building placed or removed, an object broken); the
## whole picture only after a growth, a load or a switch of world.

const BORDER := 1
const BOX := Vector2i(44, 36)        ## the picture area in pixels (fixed: the HUD width; was 48 x 40, 2 px border)
## Tiles around a placed / removed building whose colour may change (its
## influence ring: the biggest radius plus tech and impressiveness bonuses).
const RING_PAD := 12
const C_NEUTRAL := DuskColours.BROWN4   ## palette brown4: camp guards
const UI_DIR := "res://assets/sprites/ui/"
const C_GRASS := DuskColours.GREEN2
const C_INSIDE := DuskColours.GREEN3
const C_WATER := DuskColours.BLUE1
const C_CAVE := DuskColours.GREY0
const C_CAVE_CLEAR := DuskColours.GREY3
const C_BUILDING := DuskColours.BROWN4
const C_ROAD := DuskColours.BROWN2
const C_KEEP := DuskColours.WHITE
const C_BARRACKS := DuskColours.RED2
const C_SOLDIER := DuskColours.WHITE
const C_SELECTED := DuskColours.GOLD3
const C_ENEMY := DuskColours.RED3
const C_VIEW := DuskColours.WHITE
const C_FILL := DuskColours.OUTLINE

var model: GridModel
var catalog: BuildingCatalog
var territory: Territory
var army: Node2D
var caves: Node2D
var camera: Camera2D
var _img: Image
var _tex: ImageTexture
var _frame: StyleBoxTexture
var _dirty := true                   ## the whole picture must be redrawn
var _part := Rect2i()                ## tiles whose pixels must be redrawn (empty = none)
## Pixels per tile: 1 for the town; a dungeon (24 x 20) uses 2 so the minimap
## keeps its size. `color_fn` (tile -> Color) replaces tile_color() for it.
var px_per_tile := 1
## Town: tiles per pixel (1.6 for the 48 x 64 map; more once the map grew).
var tiles_per_px := 1.0
var _img_off := Vector2i.ZERO        ## picture offset inside the box (centred)
var _town_model: GridModel           ## the town's model (its signals only matter while it is shown)
## Biome colours (data/biomes.json "minimap"); meadow = the constants above.
var c_grass := C_GRASS
var c_inside := C_INSIDE
var c_water := C_WATER
var c_rock := DuskColours.GREY1
const C_OBJECT := DuskColours.BROWN3
const C_TREE := DuskColours.GREEN1   ## palette green1: a tree (darker than grass)
var color_fn: Callable = Callable()
## raids.gd (town only): raiders blink gold/red; with the Lookouts tech a cave
## whose raid is counting down blinks too.
var raids: Node
## trees.gd (village mode): a tree tile draws as C_TREE instead of C_OBJECT.
var trees: Node2D = null
const C_RAID := DuskColours.GOLD3
## Raid warning (polish D2): a raid party arrived from `sides` (0 N, 1 E, 2 S,
## 3 W, as raids.gd writes on each raider): a red band blinks on that edge of
## the box for RAID_FLASH seconds. Off with Settings > Graphics "Effects".
const C_WARN := DuskColours.RED3      ## palette red3 (bright: the HUD sits at half opacity unless hovered)
const RAID_FLASH := 1.6
var raid_flash := 0.0                ## seconds of warning left
var raid_sides: Array = []


func setup(p_model: GridModel, p_catalog: BuildingCatalog, p_territory: Territory,
		p_army: Node2D, p_caves: Node2D, p_camera: Camera2D) -> void:
	model = p_model
	catalog = p_catalog
	territory = p_territory
	army = p_army
	caves = p_caves
	camera = p_camera
	custom_minimum_size = Vector2(BOX.x + BORDER * 2, BOX.y + BORDER * 2)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	if ResourceLoader.exists(UI_DIR + "minimap_frame.png"):
		_frame = StyleBoxTexture.new()
		_frame.texture = load(UI_DIR + "minimap_frame.png")
		_frame.set_texture_margin_all(BORDER)
	_town_model = p_model
	# Methods, not lambdas: a lambda holding the model inside the model's own
	# signal would keep it alive for ever (a reference cycle).
	p_model.building_placed.connect(_on_town_placed)
	p_model.building_removed.connect(_on_town_removed)
	p_model.terrain_changed.connect(_on_town_terrain)
	p_model.terrain_changed_many.connect(_on_town_terrain_many)
	p_model.bounds_changed.connect(_on_town_grown)
	if caves.has_signal("cave_cleared"):
		caves.cave_cleared.connect(_on_cave_cleared)
	_fit()


func _on_town_placed(id: int) -> void:
	_changed_building(_town_model, _town_model.buildings_view().get(id, {}))


func _on_town_removed(_id: int, info: Dictionary) -> void:
	_changed_building(_town_model, info)


func _on_town_terrain(c: Vector2i) -> void:
	_changed(_town_model, Rect2i(c, Vector2i.ONE))


func _on_town_terrain_many(cells: Array) -> void:
	for c in cells:
		_changed(_town_model, Rect2i(c, Vector2i.ONE))


func _on_cave_cleared(c: Dictionary, _paid: Dictionary) -> void:
	_changed(_town_model, Rect2i(Vector2i(c.tile), Vector2i(2, 2)))


## The land grew: a new scale, the whole picture again (now, or when the town
## is back on the minimap).
func _on_town_grown(_old: Rect2i, _new: Rect2i) -> void:
	if model == _town_model:
		_fit()


func _changed_building(m: GridModel, info: Dictionary) -> void:
	if info.is_empty():
		_changed(m, Rect2i())
		return
	_changed(m, Rect2i(info.origin, info.size).grow(RING_PAD))


## Part of the picture is out of date (`r` in tiles; empty = all of it).
func _changed(m: GridModel, r: Rect2i) -> void:
	if m != model:
		return   # a dungeon is on the minimap: the town's picture is redrawn when it comes back
	if r.size == Vector2i.ZERO:
		_dirty = true
	elif _part.size == Vector2i.ZERO:
		_part = r
	else:
		_part = _part.merge(r)


## Picture size, scale and offset for the world on the minimap; the next
## frame redraws it whole.
func _fit() -> void:
	if color_fn.is_valid() or px_per_tile != 1:
		tiles_per_px = 1.0   # a dungeon: drawn at px_per_tile pixels per tile
		_img_off = Vector2i.ZERO
		_img = Image.create(model.width, model.height, false, Image.FORMAT_RGBA8)
	else:
		tiles_per_px = maxf(1.0, maxf(float(model.width) / BOX.x, float(model.height) / BOX.y))
		var pic := Vector2i(mini(ceili(model.width / tiles_per_px), BOX.x), mini(ceili(model.height / tiles_per_px), BOX.y))
		_img_off = (BOX - pic) / 2
		_img = Image.create(pic.x, pic.y, false, Image.FORMAT_RGBA8)
	_tex = ImageTexture.create_from_image(_img)
	_part = Rect2i()
	_dirty = true
	queue_redraw()


## Show another world (a dungeon) or, with the town's own model/army and
## scale 1, the town again.
func set_world(p_model: GridModel, p_army: Node2D, scale: int, p_color_fn: Callable) -> void:
	model = p_model
	army = p_army
	px_per_tile = scale
	color_fn = p_color_fn
	_fit()


## Ground / inside / liquid / rock colours for the map's biome.
func set_biome(colours: Dictionary) -> void:
	c_grass = Color(str(colours.get("ground", C_GRASS.to_html(false))))
	c_inside = Color(str(colours.get("inside", C_INSIDE.to_html(false))))
	c_water = Color(str(colours.get("liquid", C_WATER.to_html(false))))
	c_rock = Color(str(colours.get("rock", c_rock.to_html(false))))
	_dirty = true


func mark_dirty() -> void:
	_dirty = true


## A raid party arrived on `sides` (0 N, 1 E, 2 S, 3 W): blink a red band on the
## box's edge on each of them (raid_warn, vfx.gd; nothing with Effects off).
func flash_raid(sides: Array) -> void:
	if not Look.effects:
		return
	raid_sides = sides.duplicate()
	raid_flash = RAID_FLASH


func _process(delta: float) -> void:
	if raid_flash > 0.0:
		raid_flash = maxf(0.0, raid_flash - delta)
	if not is_visible_in_tree():
		return
	if _dirty:
		_refresh_terrain()
	elif _part.size != Vector2i.ZERO:
		_refresh_part(_part)
	queue_redraw()


## True while any raider is marching on or attacking the town. Reads the town's
## army, so it is right while a dungeon is on the minimap too.
func raid_alert() -> bool:
	return raids != null and not raids.raiders().is_empty()


## The one red of the raid warning: D2's edge flash and the frame share it.
func raid_frame_color() -> Color:
	return C_WARN


## True while the red raid frame is drawn at time `ms` (now when negative).
## Blinks on the same 250 ms beat as the raider marks; steady under Reduce motion.
func raid_frame_on(ms: int = -1) -> bool:
	if not raid_alert():
		return false
	if Look.reduce_motion:
		return true
	var t := Time.get_ticks_msec() if ms < 0 else ms
	return int(t / 250) % 2 == 0


## Colour of tile `c` on the minimap (also used by tests).
func tile_color(c: Vector2i) -> Color:
	return _ranked(c)[1]


## [rank, colour] of tile `c`: when one pixel shows several tiles, the highest
## rank wins (the Keep 9 ... grass 1).
func _ranked(c: Vector2i) -> Array:
	var kind := model.terrain_at(c)
	if kind == "water":
		return [3, c_water]
	if kind == "rock":
		return [3, c_rock]
	if kind == "object":
		if trees != null and not trees.tree_at(c).is_empty():
			return [4, C_TREE]
		return [4, C_OBJECT]
	if kind == "cave":
		for cave in caves.caves:
			if Rect2i(cave.tile, Vector2i(2, 2)).has_point(c):
				return [5, C_CAVE_CLEAR if cave.cleared else C_CAVE]
		return [5, C_CAVE]
	var id := model.building_at(c)
	if id != GridModel.NO_BUILDING:
		var t := catalog.get_type(model.buildings_view()[id].type)
		if t.get("keep", false):
			return [9, C_KEEP]
		if t.has("trains"):
			return [8, C_BARRACKS]
		if t.has("walk_cost"):
			return [6, C_ROAD]
		if t.get("underlay", "") == "water":
			return [5, C_WATER]
		return [7, C_BUILDING]
	return [2, c_inside] if territory and territory.is_inside(c) else [1, c_grass]


## Tiles shown by picture pixel `p` (town; a single tile at 1 tile per pixel).
func _block(p: Vector2i) -> Rect2i:
	var s := tiles_per_px
	var o := model.origin
	var x0 := o.x + floori(p.x * s)
	var y0 := o.y + floori(p.y * s)
	var x1 := maxi(mini(o.x + floori((p.x + 1) * s), o.x + model.width), x0 + 1)
	var y1 := maxi(mini(o.y + floori((p.y + 1) * s), o.y + model.height), y0 + 1)
	return Rect2i(x0, y0, x1 - x0, y1 - y0)


## Picture pixel of tile `t` (town): the pixel whose _block() holds the tile
## (tile d is in block p when floor(p*s) <= d < floor((p+1)*s), so
## p = ceil((d+1)/s) - 1; plain floor(d/s) disagreed with _block() on a grown
## map, e.g. tile 3 at 3.5 tiles per pixel, so a partial refresh could miss it).
func tile_px(t: Vector2i) -> Vector2i:
	var d := t - model.origin
	if tiles_per_px == 1.0:
		return d
	return Vector2i(ceili((d.x + 1) / tiles_per_px) - 1, ceili((d.y + 1) / tiles_per_px) - 1)


func _pixel_color(p: Vector2i) -> Color:
	if color_fn.is_valid():
		return color_fn.call(p)
	if tiles_per_px == 1.0:
		return tile_color(model.origin + p)
	var b := _block(p)
	var best: Array = [-1, c_grass]
	for y in range(b.position.y, b.end.y):
		for x in range(b.position.x, b.end.x):
			var rc: Array = _ranked(Vector2i(x, y))
			if rc[0] > best[0]:
				best = rc
	return best[1]


func _refresh_terrain() -> void:
	for y in _img.get_height():
		for x in _img.get_width():
			_img.set_pixel(x, y, _pixel_color(Vector2i(x, y)))
	_tex.update(_img)
	_dirty = false
	_part = Rect2i()


## Redraw the pixels that show tiles `r` (town only; a dungeon is redrawn whole).
func _refresh_part(r: Rect2i) -> void:
	_part = Rect2i()
	if color_fn.is_valid() or px_per_tile != 1:
		_refresh_terrain()
		return
	var land := model.bounds
	r = r.intersection(land)
	if r.size == Vector2i.ZERO:
		return
	var a := tile_px(r.position)
	var b := tile_px(r.end - Vector2i.ONE)
	for y in range(maxi(a.y, 0), mini(b.y + 1, _img.get_height())):
		for x in range(maxi(a.x, 0), mini(b.x + 1, _img.get_width())):
			_img.set_pixel(x, y, _pixel_color(Vector2i(x, y)))
	_tex.update(_img)


## Camera view in minimap pixels (whole pixels). The zoom: at 0.5x the view
## shows twice as many tiles each way, at 2x half as many.
func view_rect() -> Rect2i:
	var zoom: float = camera.zoom_factor()
	var tiles: Vector2 = Vector2(camera.view_size.x, camera.view_size.y - camera.bottom_margin) / 16.0 / zoom
	if color_fn.is_valid() or px_per_tile != 1:
		var k := px_per_tile
		return Rect2i(Vector2i(BORDER, BORDER) + camera.cam * k / 16, Vector2i((tiles * k).round()))
	var s := tiles_per_px
	var p := (Vector2(camera.cam) / 16.0 - Vector2(model.origin)) / s
	return Rect2i(Vector2i(BORDER, BORDER) + _img_off + Vector2i(p.floor()), Vector2i((tiles / s).round()))


## World pixel that minimap point `local` stands for.
func local_to_world(local: Vector2) -> Vector2:
	if color_fn.is_valid() or px_per_tile != 1:
		var t := ((local - Vector2(BORDER, BORDER)) / px_per_tile).floor()
		t = t.clamp(Vector2.ZERO, Vector2(model.width - 1, model.height - 1))
		return t * 16.0 + Vector2(8, 8)
	var p := (local - Vector2(BORDER, BORDER) - Vector2(_img_off)).floor()
	var o := Vector2(model.origin)
	var tile := o + ((p + Vector2(0.5, 0.5)) * tiles_per_px).floor() if tiles_per_px != 1.0 else o + p
	tile = tile.clamp(o, o + Vector2(model.width - 1, model.height - 1))
	return tile * 16.0 + Vector2(8, 8)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		camera.ease_to(local_to_world(event.position))   # D3: eases over 0.25 s
		accept_event()
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		camera.jump_to(local_to_world(event.position))
		accept_event()


## Top-left of tile `t`'s mark in minimap pixels (town or dungeon).
func _mark_at(t: Vector2i) -> Vector2:
	if color_fn.is_valid() or px_per_tile != 1:
		return Vector2(t * px_per_tile) + Vector2(BORDER, BORDER)
	return Vector2(tile_px(t) + _img_off) + Vector2(BORDER, BORDER)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	if _frame:
		draw_style_box(_frame, r)
	else:
		draw_rect(r, C_FILL)
	var k := px_per_tile
	var town := not color_fn.is_valid() and k == 1
	if town:
		draw_texture(_tex, Vector2(BORDER, BORDER) + Vector2(_img_off))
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
		var at := _mark_at(t)
		if u.has("raid") and town:
			# raiders: a blinking 2x2 mark so they stand out from cave enemies
			draw_rect(Rect2(at - Vector2.ONE, Vector2(2, 2)), C_RAID if blink else C_ENEMY)
			continue
		draw_rect(Rect2(at, Vector2.ONE * k), col)
	if raids and town and raids.lookouts and blink:
		for p in raids.pending:
			var c: Dictionary = caves.get_cave(str(p.cave))
			if not c.is_empty():
				draw_rect(Rect2(_mark_at(c.tile) - Vector2.ONE, Vector2(4, 4)), C_RAID, false, 1.0)
	if Look.effects and town and raid_flash > 0.0:
		# Raid warning: a blinking 3 px red band on the edge the party comes in from.
		var a := (1.0 if int(raid_flash * 10.0) % 2 == 0 else 0.8) * clampf(raid_flash / 0.5, 0.0, 1.0)
		var col := Color(C_WARN.r, C_WARN.g, C_WARN.b, a)
		for side in raid_sides:
			match int(side):
				0:
					draw_rect(Rect2(BORDER, BORDER, BOX.x, 3), col)
				1:
					draw_rect(Rect2(BORDER + BOX.x - 3, BORDER, 3, BOX.y), col)
				2:
					draw_rect(Rect2(BORDER, BORDER + BOX.y - 3, BOX.x, 3), col)
				3:
					draw_rect(Rect2(BORDER, BORDER, 3, BOX.y), col)
	var v := view_rect()
	draw_rect(Rect2(v.position.x, v.position.y, v.size.x, 1), C_VIEW)
	draw_rect(Rect2(v.position.x, v.end.y - 1, v.size.x, 1), C_VIEW)
	draw_rect(Rect2(v.position.x, v.position.y, 1, v.size.y), C_VIEW)
	draw_rect(Rect2(v.end.x - 1, v.position.y, 1, v.size.y), C_VIEW)
	if raid_frame_on():
		# QoL: raiders in the town blink the box's 1 px frame red (steady under
		# Reduce motion), in the town view and while a dungeon is shown.
		var col := raid_frame_color()
		var th := float(BORDER)
		draw_rect(Rect2(0, 0, size.x, th), col)
		draw_rect(Rect2(0, size.y - th, size.x, th), col)
		draw_rect(Rect2(0, th, th, size.y - th * 2.0), col)
		draw_rect(Rect2(size.x - th, th, th, size.y - th * 2.0), col)
