extends Node2D
## The world flags (armies.gd): a pole with cloth in the army's colour and the
## number of its living soldiers above it, drawn above the map. While a flag is
## being pulled out of a military building it shows the flag under the pointer
## with the count the drag will give, and the sizing ring around the building.
##
## Input lives in grid_view.gd (it owns the mouse); this node only draws, and
## reads `pull_*`, which grid_view sets.
##
## polish D1: the cloth waves (its last column steps one pixel up, straight, one
## pixel down every WAVE_S) while Settings > Graphics > Reduce motion is off;
## then it is drawn exactly as on polish. A separate `time` clock; the flags are
## drawn again only when the cloth's frame changes.

const TILE := 16
const POLE_H := 11
const CLOTH_W := 8
const CLOTH_H := 6
const COL_POLE := Color("f4efe2")
const COL_OUTLINE := Color("1a1420")
const COL_RING := Color("f4efe2")
const COL_RING_SHADE := Color("1a1420")
## The cloth's last column, frame by frame (polish D1): straight, one pixel up,
## one pixel down. The flag is drawn again only when the frame changes.
const WAVE := [0, -1, 1]
const WAVE_S := 0.3

var armies: Armies
var army: Node2D            ## army.gd: its tiny digit font draws the numbers
## The idle clock (polish D1): how long the flags have waved.
var time := 0.0
var _wave_drawn := 0
var _was_live := true
## The army node whose flags this view draws (a dungeon world's own flags
## view: only flags with soldiers in it, standing at their centre). Null = the
## town: every flag, at its own tile.
var source: Node2D = null

## Pull (grid_view): the kind of flag being dragged off a building, where it is,
## where the building's centre (the ring) is, and the count the drag gives.
var pull_kind := ""
var pull_pos := Vector2.ZERO
var pull_origin := Vector2.ZERO
var pull_count := 0


func setup(p_armies: Armies, p_army: Node2D) -> void:
	armies = p_armies
	army = p_army
	armies.changed.connect(queue_redraw)
	army.selection_changed.connect(queue_redraw)


func _process(delta: float) -> void:
	if source != null or pull_kind != "":
		queue_redraw()
		return
	if armies == null or armies.flags.is_empty():
		return
	# The wave (polish D1): the clock runs, and the flags are drawn again only
	# when the cloth's frame (or the Reduce motion switch) changes.
	var live := Look.motion()
	if live:
		time += delta
	var w := cloth_wave()
	if w != _wave_drawn or live != _was_live:
		_wave_drawn = w
		_was_live = live
		queue_redraw()


## The cloth's last column now: 0, -1 or +1 pixels; 0 (straight, as on polish)
## with Settings > Graphics > Reduce motion. `t` < 0 = the clock now.
func cloth_wave(t := -1.0) -> int:
	if not Look.motion():
		return 0
	return int(WAVE[int(floor((time if t < 0.0 else t) / WAVE_S)) % WAVE.size()])


func _draw() -> void:
	if armies == null:
		return
	for f in armies.flags:
		var at := _flag_position(f)
		if at == Vector2.INF:
			continue
		_draw_flag(f, at, _count(f), 1.0, flag_text(f))
	if pull_kind != "" and pull_count > 0:
		_draw_pull()


## The pulled flag: the sizing ring around the building, the ghost flag under
## the pointer, and the number it will hold above it.
func _draw_pull() -> void:
	var r: float = Armies.ring_radius(pull_count)
	_dashed_circle(pull_origin, r, COL_RING)
	_dashed_circle(pull_origin, r + 1.0, COL_RING_SHADE)
	_draw_flag({"id": 0, "kind": pull_kind, "colour": _kind_colour(pull_kind)}, pull_pos, pull_count, 0.75)
	if army != null:
		var text := str(pull_count)
		var w: int = army.text_width(text)
		army._draw_text(text, pull_pos + Vector2(-floori(w / 2.0), -12), self)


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


## The number above a flag: "ready/total" while any of its soldiers are still
## training (also "0/10" right after a pull), the plain ready count when the
## queue is empty ("" at 0). Dungeon flags keep the plain count of soldiers in
## the dungeon.
func flag_text(f: Dictionary) -> String:
	var ready := _count(f)
	if source == null:
		var pending: int = int(armies.pending_of(int(f.get("id", 0))))
		if pending > 0:
			return "%d/%d" % [ready, ready + pending]
	return str(ready) if ready > 0 else ""


## Where the pole of a flag at world point `at` stands (base of the pole).
static func pole_base(at: Vector2) -> Vector2:
	return at + Vector2(0, 6)


func _draw_flag(f: Dictionary, at: Vector2, n: int, alpha := 1.0, label := "") -> void:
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
	# The cloth's last column trails one pixel up or down (polish D1): with the
	# wave at 0 this is exactly the flag polish draws.
	var dy := cloth_wave()
	draw_rect(Rect2(top + Vector2(0, 1), Vector2(CLOTH_W - 1, CLOTH_H)), COL_OUTLINE * Color(1, 1, 1, alpha))
	draw_rect(Rect2(top + Vector2(1, 2), Vector2(CLOTH_W - 3, CLOTH_H - 2)), cloth)
	draw_rect(Rect2(top + Vector2(CLOTH_W - 2, 1 + dy), Vector2(2, CLOTH_H)), COL_OUTLINE * Color(1, 1, 1, alpha))
	draw_rect(Rect2(top + Vector2(CLOTH_W - 2, 2 + dy), Vector2(1, CLOTH_H - 2)), cloth)
	# Kind mark: a light bar (Shieldmen) or a notch (Archers). Kept on the hoist
	# side of the cloth (within x 1..5), so it moves with the cloth, not the tail.
	if str(f.get("kind", "")) == "ranged":
		draw_rect(Rect2(top + Vector2(3, 3), Vector2(3, 1)), COL_OUTLINE * Color(1, 1, 1, alpha))
	else:
		draw_rect(Rect2(top + Vector2(3, 3), Vector2(2, 1)), Color(1, 1, 1, 0.8 * alpha))
		draw_rect(Rect2(top + Vector2(3, 4), Vector2(2, 1)), Color(1, 1, 1, 0.8 * alpha))
	if alpha >= 1.0 and army != null:
		var s := label
		if s == "" and n > 0:
			s = str(n)
		if s != "":
			army._draw_text(s, base + Vector2(-floori(army.text_width(s) / 2.0), -POLE_H - 8), self)


## The ring as wide as dragging to that size gives, and the number above the
## pointer: "5" = it will hold 5 soldiers.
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
