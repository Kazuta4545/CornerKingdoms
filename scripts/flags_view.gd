extends Node2D
## The world flags (armies.gd): a pole with cloth in the army's colour and the
## number of its living soldiers above it, drawn above the map. While the ring
## is being dragged it shows the ring and, above the pointer, the number of
## soldiers the army will hold; while a flag is being pulled out of a Barracks
## it shows the flag following the pointer.
##
## Input lives in grid_view.gd (it owns the mouse); this node only draws, and
## reads `drag_*` / `pull_*`, which grid_view sets.

const TILE := 16
const POLE_H := 11
const CLOTH_W := 8
const CLOTH_H := 6
const COL_POLE := Color("f4efe2")
const COL_OUTLINE := Color("1a1420")
const COL_RING := Color("f4efe2")
const COL_RING_SHADE := Color("1a1420")

var armies: Armies
var army: Node2D            ## army.gd: its tiny digit font draws the numbers
## The army node whose flags this view draws (a dungeon world's own flags
## view: only flags with soldiers in it, standing at their centre). Null = the
## town: every flag, at its own tile.
var source: Node2D = null

## Ring drag (grid_view): the flag being sized and where the pointer is.
var drag_id := 0
var drag_pos := Vector2.ZERO
## Pull (grid_view): the kind of flag being dragged off a Barracks, where it is.
var pull_kind := ""
var pull_pos := Vector2.ZERO


func setup(p_armies: Armies, p_army: Node2D) -> void:
	armies = p_armies
	army = p_army
	armies.changed.connect(queue_redraw)
	army.selection_changed.connect(queue_redraw)


func _process(_delta: float) -> void:
	if source != null or drag_id != 0 or pull_kind != "":
		queue_redraw()


func _draw() -> void:
	if armies == null:
		return
	for f in armies.flags:
		var at := _flag_position(f)
		if at == Vector2.INF:
			continue
		_draw_flag(f, at, _count(f))
	if pull_kind != "" and (armies == null or armies.free_count(pull_kind) > 0):
		_draw_flag({"id": 0, "kind": pull_kind, "colour": _kind_colour(pull_kind)}, pull_pos, 1, 0.75)
	if drag_id != 0:
		_draw_ring()


## Where this view stands flag `f`: the town flag's own tile, or (in a dungeon)
## the middle of the soldiers it holds down there. INF = not on this map.
func _flag_position(f: Dictionary) -> Vector2:
	if source == null:
		return armies.center_of(f.tile)
	var list: Array = armies.units_in(source, int(f.id))
	if list.is_empty():
		return Vector2.INF
	var sum := Vector2.ZERO
	for u in list:
		sum += u.pos
	return sum / float(list.size())


func _count(f: Dictionary) -> int:
	if source == null:
		return int(armies.count_of(int(f.id)))
	return armies.units_in(source, int(f.id)).size()


## Where the pole of a flag at world point `at` stands (base of the pole).
static func pole_base(at: Vector2) -> Vector2:
	return at + Vector2(0, 6)


func _draw_flag(f: Dictionary, at: Vector2, n: int, alpha := 1.0) -> void:
	if at == Vector2.INF:
		return
	var cloth := Color(str(f.get("colour", "c2493a")))
	cloth.a = alpha
	var base := pole_base(at)
	if armies.selected_id == int(f.get("id", 0)) and int(f.get("id", 0)) != 0:
		# Selected: a bright foot under the pole.
		draw_rect(Rect2(base + Vector2(-3, -1), Vector2(7, 2)), Color(1, 1, 1, 0.85 * alpha))
	# 2 px pole (shade + light) with the cloth on the right of the top.
	draw_rect(Rect2(base + Vector2(-1, -POLE_H), Vector2(1, POLE_H + 1)), COL_POLE * Color(1, 1, 1, alpha))
	draw_rect(Rect2(base + Vector2(0, -POLE_H), Vector2(1, POLE_H + 1)), COL_OUTLINE * Color(1, 1, 1, alpha))
	var top := base + Vector2(1, -POLE_H)
	draw_rect(Rect2(top + Vector2(0, 1), Vector2(CLOTH_W, CLOTH_H)), COL_OUTLINE * Color(1, 1, 1, alpha))
	draw_rect(Rect2(top + Vector2(1, 2), Vector2(CLOTH_W - 2, CLOTH_H - 2)), cloth)
	# Kind mark: a light bar (Shieldmen) or a notch (Archers).
	if str(f.get("kind", "")) == "ranged":
		draw_rect(Rect2(top + Vector2(3, 3), Vector2(4, 1)), COL_OUTLINE * Color(1, 1, 1, alpha))
	else:
		draw_rect(Rect2(top + Vector2(3, 3), Vector2(2, 1)), Color(1, 1, 1, 0.8 * alpha))
		draw_rect(Rect2(top + Vector2(3, 4), Vector2(2, 1)), Color(1, 1, 1, 0.8 * alpha))
	if n > 0 and alpha >= 1.0 and army != null:
		army._draw_text(str(n), base + Vector2(-floori(army.text_width(str(n)) / 2.0), -POLE_H - 8), self)


## The ring as wide as dragging to that size gives, and the number above the
## pointer: "5" = it will hold 5 soldiers; "0" = letting go disbands it.
func _draw_ring() -> void:
	var f: Dictionary = armies.flag_of(drag_id)
	if f.is_empty():
		return
	var c: Vector2 = armies.center_of(f.tile)
	var n: int = armies.size_for_distance(drag_pos.distance_to(c))
	var r: float = Armies.ring_radius(n)
	_dashed_circle(c, r, COL_RING)
	_dashed_circle(c, r + 1.0, COL_RING_SHADE)
	if army != null:
		var text := str(n)
		var w: int = army.text_width(text)
		army._draw_text(text, drag_pos + Vector2(-floori(w / 2.0), -12), self)


func _dashed_circle(c: Vector2, r: float, col: Color) -> void:
	var steps := maxi(24, int(r * 3.0))
	var last := c + Vector2(r, 0)
	for i in range(1, steps + 1):
		var a := TAU * float(i) / float(steps)
		var p := c + Vector2(cos(a), sin(a)) * r
		if i % 2 == 0:
			draw_line(last, p, col, 1.0)
		last = p


func _kind_colour(kind: String) -> String:
	if armies != null:
		for f in armies.flags:
			if str(f.kind) == kind:
				return str(f.colour)
	return Armies.kind_colour(kind)
