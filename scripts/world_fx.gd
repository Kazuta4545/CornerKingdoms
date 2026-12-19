extends Node2D
## The map's one shared drawer for the short-lived "the city just did that"
## texts and thunks (polish D3), so a busy minute never makes a node per text:
##   floats   "+5 wood" rises 12 px over LIFE s and fades, at the building that
##            delivered the load (a producer's carrier took a load out of its
##            buffer: economy.gd take_load). At most MAX_TEXT are alive; the
##            oldest is dropped when a newer one arrives.
##   thunks   a building that was just placed dips 2 px (the bottom rows only,
##            whole pixels, no scaling) and rises back over THUNK_SECONDS.
## Everything is drawn from this one CanvasItem in _draw() (plain draw_string /
## draw_texture_rect_region: no node per effect, nothing when idle). Float texts
## are drawn at the screen's text size whatever the zoom, like float_text.gd;
## the thunk is drawn in world pixels, with the buildings.
## Logic is stepped by tick(dt) (tests and _process), in real seconds.

const MAX_TEXT := 8
const LIFE := 0.9
const RISE := 12.0
const FONT_SIZE := preload("res://scripts/ui_kit.gd").FONT_SIZE
const COLOR := DuskColours.GOLD2   ## palette gold2 (the same as float_text.gd)
## Dusk C-life (U3): one 1 px dark outline under the fill (palette outline).
const OUTLINE := DuskColours.OUTLINE
const OUTLINE_PX := 1
const STACK_PX := 5.0            ## a new float on a live one stacks 5 px up
const STACK_DX := 20.0
const STACK_DY := 4.0
const ARC_PX := 2.0              ## the slight sideways arc as it rises
const THUNK_SECONDS := 0.15
const THUNK_PX := 2
const TILE := 16

var economy: Economy
var model: GridModel
var catalog: BuildingCatalog
var view: Node2D                 ## grid_view.gd: the building textures to squash
var camera: Camera2D

var _floats: Array[Dictionary] = []   ## [{ "text", "at", "age" }]
var _thunks: Array[Dictionary] = []   ## [{ "id", "age" }]
var _last_buf: Dictionary = {}        ## producer id -> the buffer amount seen last


func setup(p_economy: Economy, p_model: GridModel, p_catalog: BuildingCatalog,
		p_view: Node2D, p_camera: Camera2D) -> void:
	economy = p_economy
	model = p_model
	catalog = p_catalog
	view = p_view
	camera = p_camera
	z_index = 4          # over the walkers, like float_text.gd
	_last_buf.clear()
	_floats.clear()
	_thunks.clear()


## A new float text ("+5 wood") at world pixel `at` (the middle of the top edge).
## U3: when it lands on a live float (same spot) it stacks STACK_PX up per
## collision; the first one stays where it was.
func spawn(text: String, at: Vector2) -> void:
	if _floats.size() >= MAX_TEXT:
		_floats.pop_front()          # cap the alive texts: the oldest goes
	var p: Vector2 = at
	var guard := 0
	while guard < 8 and _stacked(p):
		p.y -= STACK_PX
		guard += 1
	_floats.append({"text": text, "at": p, "age": 0.0})
	queue_redraw()


## U3: a live float sits at `p`'s spot already.
func _stacked(p: Vector2) -> bool:
	for f in _floats:
		if absf(float(f.at.x) - p.x) < STACK_DX and absf(float(f.at.y) - p.y) < STACK_DY:
			return true
	return false


## The squash a placement does: the building at `id` dips and rises back.
func thunk(id: int) -> void:
	_thunks.append({"id": id, "age": 0.0})
	queue_redraw()


## How many float texts are alive right now.
func active() -> int:
	return _floats.size()


## Seconds left of the longest running squash (0 = none).
func thunk_left() -> float:
	var left := 0.0
	for t in _thunks:
		left = maxf(left, THUNK_SECONDS - float(t.age))
	return left


func _process(delta: float) -> void:
	tick(GameSpeed.real_delta(delta))


## Advance every effect by `dt` real seconds and look for loads that just left
## a building.
func tick(dt: float) -> void:
	if dt <= 0.0:
		return
	_detect_deliveries()
	for f in _floats:
		f.age = float(f.age) + dt
	_floats = _floats.filter(func(f): return float(f.age) < LIFE)
	for t in _thunks:
		t.age = float(t.age) + dt
	_thunks = _thunks.filter(func(t): return float(t.age) < THUNK_SECONDS)
	queue_redraw()


## A producer's buffer only drops when its carrier takes a load (economy.gd
## take_load: a delivery on its way). That is the "+5 wood" moment, at the
## building that made it. (No carrier = the stock gains it directly: there is
## no single delivery to point at, and nothing pops.)
func _detect_deliveries() -> void:
	if economy == null or model == null or catalog == null:
		return
	if not economy.hauling():
		return
	var all: Dictionary = model.buildings_view()
	for id in economy.buffers:
		if not all.has(id):
			_last_buf.erase(id)
			continue
		var now := float(economy.buffers[id])
		var before := float(_last_buf.get(id, now))
		_last_buf[id] = now
		var type: Dictionary = catalog.get_type(str(all[id].type))
		var res: String = Economy.carry_res(type)
		if res == "":
			continue
		var load: float = economy.load_of(type)
		if load <= 0.0 or now > before - load * 0.5:
			continue
		var info: Dictionary = all[id]
		var at := Vector2((float(info.origin.x) + float(info.size.x) * 0.5) * TILE,
			float(info.origin.y) * TILE - 2.0)
		spawn("+%s %s" % [Economy.num_text(load), res.capitalize()], at)   # "+5 Wood"


func _draw() -> void:
	if model != null:
		for t in _thunks:
			_draw_thunk(t)
	if _floats.is_empty():
		return
	# Float texts are UI, not land: the same 10 px letters at every zoom.
	var z: float = camera.zoom_factor() if camera != null else 1.0
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE / z)
	var font := ThemeDB.fallback_font
	for f in _floats:
		var k: float = clampf(float(f.age) / LIFE, 0.0, 1.0)
		var col := COLOR
		col.a = 1.0 - k
		var w: float = font.get_string_size(str(f.text), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
		var at: Vector2 = Vector2(f.at) * z
		var ocol := OUTLINE
		ocol.a = 1.0 - k
		# U3: a slight arc, one 1 px dark outline, then the fill.
		var pos := Vector2(at.x - roundf(w / 2.0) + roundf(sin(k * PI) * ARC_PX), at.y - roundf(RISE * k))
		draw_string_outline(font, pos, str(f.text), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, OUTLINE_PX, ocol)
		draw_string(font, pos, str(f.text), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, col)


## The bottom (h - cut) pixel rows of the building, on whole pixels: it looks
## pressed 2 px into the ground and rises back to full height.
func _draw_thunk(t: Dictionary) -> void:
	if view == null or not view.has_method("building_texture"):
		return
	var info: Dictionary = model.get_building(int(t.id))
	if info.is_empty():
		return
	var tex: Texture2D = view.building_texture(int(t.id), info)
	if tex == null:
		return
	var rect := Rect2(Vector2(info.origin) * TILE, Vector2(info.size) * TILE)
	var k: float = clampf(float(t.age) / THUNK_SECONDS, 0.0, 1.0)
	var cut: float = roundf(float(THUNK_PX) * (1.0 - k))
	if cut <= 0.0 or cut >= rect.size.y:
		return
	var sy: float = float(tex.get_height()) / maxf(rect.size.y, 1.0)
	draw_texture_rect_region(tex,
		Rect2(rect.position.x, rect.position.y + cut, rect.size.x, rect.size.y - cut),
		Rect2(0.0, cut * sy, float(tex.get_width()), (rect.size.y - cut) * sy))
