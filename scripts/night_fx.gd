extends Node2D
## Night ambience per biome (Jamie, 2026-12-14): looks only, no rule reads it.
## One CanvasItem on day_night's overlay layer (above lights.gd's added glows,
## under the lit windows), drawn in world pixels:
##   biome "meadow"   fireflies: small green dots drifting slowly, each with a
##                    tiny soft green light round it;
##   biome "tundra"   frost fairy essence: pale blue-white motes drifting and
##                    twinkling, each a tiny cool light.
## The map is picked by its biome (data/biomes.json key, from map_data.biome),
## so any new map of that biome gets it too. A volcanic map's lava pools are
## drawn by lights.gd through its atlas instead; other biomes get nothing.
## At most MAX_MOTES (24) motes on screen; their places come from seeded hashes
## of world cells (no simulation), only the cells overlapping the camera view
## are looked at. Nothing by day: modulate follows day_night's glow (0 = day)
## and it is hidden at glow 0. Off with Look.lights. With Look.reduce_motion
## they stand still: no drift, no twinkle.

const MAX_MOTES := 24
const TILE := 16
const CELL := 3            ## world cells of CELL x CELL tiles: at most one mote each
const MARGIN := 8.0        ## world px past the view a mote may still show
const CORE := {"firefly": DuskColours.GOLD3, "frost": DuskColours.FOG2}
const HALO := {"firefly": DuskColours.GREEN5, "frost": DuskColours.FOG1}

var day_night: Node
var biome := ""
var kind := ""             ## "firefly" | "frost" | ""
## [{base: Vector2 world px, phase: float, rate: float, phase2: float}]
var motes: Array = []
var _view := Rect2()
var _mote_t := 0.0         ## seconds the picture shows (frozen under Reduce motion)
var _drawn_t := -1.0
var _look_rev := -1
var _glow := -1.0


func setup(p_day_night: Node) -> void:
	day_night = p_day_night
	name = "NightFx"
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat
	var main = day_night.main
	var map_data: Dictionary = main.map_data if main != null and main.get("map_data") != null else {}
	biome = str(map_data.get("biome", "meadow"))
	kind = kind_for(biome)
	visible = false


## The motes a biome gets: "firefly" (meadow), "frost" (tundra), none.
static func kind_for(b: String) -> String:
	match b:
		"meadow":
			return "firefly"
		"tundra":
			return "frost"
	return ""


## Called by day_night every frame while its look shows: `glow` is the phase's
## strength (0 by day), `view` the world pixels the camera sees.
func refresh(glow: float, view: Rect2) -> void:
	visible = glow > 0.0 and Look.lights and kind != ""
	if not visible:
		_mote_t = 0.0
		return
	modulate.a = clampf(glow, 0.0, 1.0)
	var motion := Look.motion()
	_mote_t = float(day_night.time) if motion else 0.0
	var moved := absf(view.position.x - _view.position.x) > 8.0 or absf(view.position.y - _view.position.y) > 8.0 \
		or view.size != _view.size
	if moved or Look.revision != _look_rev:
		_view = view
		_look_rev = Look.revision
		motes = collect(view)
		queue_redraw()
	elif not is_equal_approx(_mote_t, _drawn_t):
		_drawn_t = _mote_t
		queue_redraw()


## Up to MAX_MOTES motes in the cells overlapping `view` (world px), each from
## a seeded hash so the same map always has the same motes in the same places.
func collect(view: Rect2) -> Array:
	var out: Array = []
	if kind == "":
		return out
	var reach := view.grow(MARGIN)
	var cs := CELL * TILE
	var x0 := floori(reach.position.x / cs)
	var y0 := floori(reach.position.y / cs)
	var x1 := floori(reach.end.x / cs)
	var y1 := floori(reach.end.y / cs)
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			var h := absi(hash("%s:%d:%d" % [kind, cx, cy]))
			if h % 5 >= 3:
				continue   # about 3 cells in 5 hold a mote
			var base := Vector2(
				float(cx * cs) + 3.0 + float((h / 7) % maxi(1, cs - 6)),
				float(cy * cs) + 3.0 + float((h / 131) % maxi(1, cs - 6)))
			if not reach.has_point(base):
				continue
			out.append({"base": base, "phase": float(h % 628) / 100.0,
				"rate": 0.16 + 0.12 * float((h / 11) % 10) / 10.0, "phase2": float((h / 53) % 628) / 100.0})
			if out.size() >= MAX_MOTES:
				return out
	return out


## A mote's place at `_mote_t`: it drifts a few px round its base, slowly.
func mote_pos(m: Dictionary) -> Vector2:
	var ph: float = m.phase
	var t := _mote_t * float(m.rate)
	var drift := 3.5 if kind == "firefly" else 5.0
	return (Vector2(m.base) + Vector2(cos(ph + t) * drift, sin(ph * 1.7 + t * 0.7) * drift * 0.7)).round()


## Its brightness now: a slow glow for the fireflies, a quicker twinkle for
## the frost motes (held at 1.0 under Reduce motion: they stand still).
func mote_alpha(m: Dictionary) -> float:
	if not Look.motion():
		return 1.0
	var w := 0.35 if kind == "firefly" else 0.7
	var speed := 1.1 if kind == "firefly" else 2.3
	return 0.55 + (0.45 * w) + (0.45 * (1.0 - w)) * sin(float(m.phase2) + _mote_t * speed)


func _draw() -> void:
	if kind == "" or motes.is_empty() or not Look.lights:
		return
	var core: Color = CORE.get(kind, DuskColours.WHITE)
	var halo: Color = HALO.get(kind, DuskColours.WHITE)
	for m in motes:
		var p: Vector2 = mote_pos(m)
		var k: float = mote_alpha(m)
		draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), Color(halo.r, halo.g, halo.b, 0.08 * k))
		draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), Color(halo.r, halo.g, halo.b, 0.22 * k))
		draw_rect(Rect2(p - Vector2(1, 1), Vector2(2, 2)), Color(core.r, core.g, core.b, 0.88 * k))
