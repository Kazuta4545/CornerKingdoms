extends Node2D
## The wolf's small effects (WOLF_CREATURE_PLAN.md 10.4-10.5; Jamie, 2026-12-14),
## drawn under the units (a child of army.gd with show_behind_parent):
##   aura   a ring of motes round the wolf that grows with its level (level 1
##          to the top level, wolf.gd level / aura_radius); it turns slowly,
##          and stands still under Look.reduce_motion;
##   Dread  six dark motes circling the Night Pelt's feet, one turn every 4 s,
##          while its Dread lasts;
##   water  three blue drops falling slowly on each Farm the Frost Warden watered,
##          while the watering lasts.
## Calm: a few pixels, slow, nothing flashes, nothing over the UI. Off in -s
## scripts (forced, like ambience.gd), off with Look.effects and frozen while
## army.animate is false.

const TILE := 16
const MOTES := 6
const TURN_SECONDS := 4.0          ## one turn of the motes
const DROP_SECONDS := 1.6          ## one drop's fall
const MOTE := DuskColours.PURPLE      ## palette: purple
const DROP := DuskColours.BLUE2      ## palette: blue2
const AURA_GREY := DuskColours.GOLD2  ## palette: gold2
const AURA_FROST := DuskColours.FOG1 ## pale blue-white
const AURA_NIGHT := DuskColours.PURPLE

## -1 = automatic (on only in the real game: the main loop has no script), 0 = off, 1 = on.
static var forced := -1


static func on() -> bool:
	if forced >= 0:
		return forced == 1
	var loop := Engine.get_main_loop()
	return loop == null or loop.get_script() == null


var wolf                           ## wolf.gd
var army                           ## army.gd
var clock := 0.0
var _drawn := false                ## something was drawn last frame (clear it once it ends)


func setup(p_wolf) -> void:
	wolf = p_wolf
	army = wolf.army
	show_behind_parent = true
	set_process(on())


func _ready() -> void:
	set_process(on())   # (Godot turns _process on when the node enters the tree)


## The level aura is on while the wolf is on the map and effects are on.
func aura_on() -> bool:
	return wolf != null and Look.effects and not wolf.unit().is_empty()


## Its radius in px: 5 at level 1, 5 more for every level (15 at level 5).
func aura_radius() -> float:
	var lv := int(wolf.level) if wolf != null else 1
	return 5.0 + 5.0 * float(maxi(1, lv) - 1)


## How far the ring has turned (0 under Look.reduce_motion: no idle motion).
func aura_angle() -> float:
	if Look.reduce_motion:
		return 0.0
	return clock / TURN_SECONDS * TAU * 0.5


func busy() -> bool:
	return wolf != null and (float(wolf.dread_left) > 0.0 or not wolf.watered.is_empty() or aura_on())


func _process(delta: float) -> void:
	if army == null or not army.animate:
		return   # frozen (screenshots)
	clock += delta
	if busy() or _drawn:
		queue_redraw()


func _draw() -> void:
	_drawn = false
	if wolf == null or not on() or not Look.effects:
		return
	var u: Dictionary = wolf.unit()
	if not u.is_empty() and aura_on():
		_draw_aura(army.elevated_pos(u).round() + Vector2(0, 4))
		_drawn = true
	if float(wolf.dread_left) > 0.0 and not u.is_empty():
		_draw_motes(army.elevated_pos(u).round() + Vector2(0, 4))
		_drawn = true
	for id in wolf.watered:
		var info: Dictionary = wolf.model.get_building(int(id))
		if not info.is_empty():
			_draw_drops(int(id), Rect2(Vector2(info.origin) * TILE, Vector2(info.size) * TILE))
			_drawn = true


func _draw_aura(at: Vector2) -> void:
	var lv := clampi(int(wolf.level), 1, 8)
	var r := aura_radius()
	var n := 8 + lv
	var col := AURA_GREY
	if str(wolf.form) == "frost":
		col = AURA_FROST
	elif str(wolf.form) == "night":
		col = AURA_NIGHT
	var a0 := aura_angle()
	for i in n:
		var a := a0 + TAU * float(i) / float(n)
		var p := (at + Vector2(cos(a) * r, sin(a) * r * 0.55)).round()
		draw_rect(Rect2(p, Vector2(2, 1) if i % 2 == 0 else Vector2(1, 1)), col)


func _draw_motes(at: Vector2) -> void:
	for i in MOTES:
		var a := clock / TURN_SECONDS * TAU + float(i) * TAU / float(MOTES)
		var p := (at + Vector2(cos(a) * 10.0, sin(a) * 4.0)).round()
		draw_rect(Rect2(p, Vector2(2, 1)), MOTE)


func _draw_drops(id: int, r: Rect2) -> void:
	for i in 3:
		var h := hash("%d:%d" % [id, i])
		var x := r.position.x + 4.0 + float(h % maxi(1, int(r.size.x) - 8))
		var y0 := r.position.y + 6.0 + float((h / 97) % maxi(1, int(r.size.y) - 14))
		var t := fposmod(clock / DROP_SECONDS + float(i) / 3.0, 1.0)
		draw_rect(Rect2(Vector2(x, y0 + roundf(t * 5.0)), Vector2(1, 2)), DROP)
