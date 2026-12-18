extends Control
## The inspector's minimap (stage 6): the whole 48 x 64 map as a small picture
## at the bottom of the panel, in the biome's own minimap colours (the ones
## `MapCatalog.preview_image` draws the New game page with — the same keys of
## data/biomes.json, drawn here from the document so an unsaved edit shows), with
## the part of the map the canvas shows outlined in white.
##
## Clicking it centres the canvas on that tile. It follows every edit (the panel
## calls `refresh()` after each change) and every camera move (the outline is
## redrawn when the visible tiles change).

const TILE := 16
## Pixels per map tile in the picture: 5 x 48 = 240 px wide, 5 x 64 = 320 px tall.
const SCALE := 5
const COLOR_CAVE := DuskColours.OUTLINE      ## outline, as preview_image draws caves
const COLOR_OBJECT := DuskColours.BROWN3    ## brown3, as preview_image draws objects
const COLOR_KEEP := DuskColours.WHITE      ## white, as preview_image draws the Keep
const COLOR_OUTLINE := DuskColours.WHITE   ## the visible canvas area
const COLOR_BORDER := Color(0, 0, 0, 0.6)

## The editor app (editor_app.gd): it owns the document and the canvas.
var app: Node
var image: Image
var texture: ImageTexture
## True once the visible canvas area has been drawn on the picture (a suite can
## see the outline really went down).
var outlined := false
## The document text the picture was built from (an edit rebuilds it).
var _doc_text := ""
var _seen := Rect2i()


func _ready() -> void:
	name = "Minimap"
	custom_minimum_size = Vector2(MapDoc.W * SCALE, MapDoc.H * SCALE)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE


## Show the document again: rebuild the picture when it changed, then redraw
## (the outline may have moved even when the map did not).
func refresh() -> void:
	if app == null or app.doc == null:
		return
	var text: String = app.doc.to_json()
	if text != _doc_text:
		_doc_text = text
		_build()
	outlined = false
	queue_redraw()


## The colour of tile `t` on the picture (the suites read it to see the doc on
## it); transparent off the map.
func tile_colour(t: Vector2i) -> Color:
	if image == null or t.x < 0 or t.y < 0 or t.x >= MapDoc.W or t.y >= MapDoc.H:
		return Color(0, 0, 0, 0)
	return image.get_pixel(t.x, t.y)


## Where tile `t` sits in this control.
func point_for_tile(t: Vector2i) -> Vector2:
	return (Vector2(t) + Vector2(0.5, 0.5)) * float(SCALE)


## The tile at `p` (inside this control).
func tile_at_point(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / float(SCALE)), floori(p.y / float(SCALE)))


## A click on the picture: the canvas centres on that tile, zoom unchanged.
func click_at(p: Vector2) -> void:
	var t := tile_at_point(p)
	if app == null or app.view == null or t.x < 0 or t.y < 0 or t.x >= MapDoc.W or t.y >= MapDoc.H:
		return
	app.view.centre_on_tile(t)


## The tiles the canvas shows now (clipped to the map): what the white outline
## goes round.
func visible_tiles() -> Rect2i:
	if app == null or app.view == null or app.doc == null:
		return Rect2i()
	var v = app.view
	var canvas: Vector2 = v.canvas_size()
	var zoom: float = maxf(0.01, float(v.zoom))
	var left: float = float(v.origin.x) + float(v.inset_left) / zoom
	var top: float = float(v.origin.y)
	var right: float = left + maxf(0.0, canvas.x) / zoom
	var bottom: float = top + maxf(0.0, canvas.y) / zoom
	var x0 := clampi(floori(left / float(TILE)), 0, MapDoc.W - 1)
	var y0 := clampi(floori(top / float(TILE)), 0, MapDoc.H - 1)
	var x1 := clampi(ceili(right / float(TILE)), x0 + 1, MapDoc.W)
	var y1 := clampi(ceili(bottom / float(TILE)), y0 + 1, MapDoc.H)
	return Rect2i(x0, y0, x1 - x0, y1 - y0)


## True once the outline has been drawn (see `outlined`).
func tiles_outlined() -> bool:
	return outlined


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		click_at(e.position)
		accept_event()


## The camera can move without the document changing: follow it.
func _process(_delta: float) -> void:
	var now := visible_tiles()
	if now != _seen:
		_seen = now
		queue_redraw()


func _build() -> void:
	var d: MapDoc = app.doc
	var mm: Dictionary = MapCatalog.biome(d.biome()).get("minimap", {})
	image = Image.create(MapDoc.W, MapDoc.H, false, Image.FORMAT_RGBA8)
	image.fill(Color(str(mm.get("ground", "31503c"))))
	for key in [["water", "liquid"], ["obstacles", "rock"]]:
		var col := Color(str(mm.get(key[1], "4b4e54")))
		for r in d.data.get(key[0], []):
			image.fill_rect(Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3])), col)
	for c in d.caves():
		var tl: Array = c.get("tile", [])
		if tl.size() >= 2:
			image.fill_rect(Rect2i(int(tl[0]), int(tl[1]), 2, 2), COLOR_CAVE)
	for o in d.objects():
		var tl: Array = o.get("tile", [])
		if tl.size() >= 2:
			var t := Vector2i(int(tl[0]), int(tl[1]))
			if t.x >= 0 and t.y >= 0 and t.x < MapDoc.W and t.y < MapDoc.H:
				image.set_pixel(t.x, t.y, COLOR_OBJECT)
	var st := d.start_tile()
	image.fill_rect(Rect2i(st.x - 1, st.y - 1, 3, 3), COLOR_KEEP)
	texture = ImageTexture.create_from_image(image)


func _draw() -> void:
	var box := Rect2(Vector2.ZERO, Vector2(MapDoc.W * SCALE, MapDoc.H * SCALE))
	if texture != null:
		draw_texture_rect(texture, box, false)
	var vis := visible_tiles()
	if vis.size.x > 0 and vis.size.y > 0:
		var r := Rect2(Vector2(vis.position) * float(SCALE), Vector2(vis.size) * float(SCALE))
		draw_rect(r, COLOR_OUTLINE, false, 1.0)
		outlined = true
	draw_rect(box, COLOR_BORDER, false, 1.0)
