extends CanvasLayer
## Dusk A-ui: the save icon. A small code-drawn ledger (9 x 9, palette colours)
## with a short progress bar that fills in 0.7 s, then a green tick, then it
## fades; or, under Look.reduce_motion, the same badge without the fade, shown
## for the same time. It shows on every successful save in the game: the pause
## menu's Save game, the autosave (main.gd _process), and the save on quit, and
## plays the quiet `save_chime`. A failed save never calls show_saved(): its
## error text (show_message / the menu's message line) shows exactly as before.
##
## Drawn with one Control's _draw() (draw_rect over a 9 x 9 char map, no
## texture, one CanvasItem), on layer 11: above the UI (3), the start screen
## (9) and the pause menu (10), under the screen transitions (20). It takes no
## input (MOUSE_FILTER_IGNORE). Sits in the bottom-right corner of the map area
## (3 px in from the canvas's right edge, just above main.map_bottom()), so on
## the 256 x 256 desktop it is above the 48 px toolbar strip and on the
## portrait phone it is above the deck: it never covers the stock bar or the
## phone deck.
##
## On / off (the `on()` pattern of day_night.gd): ON in the real game, OFF in
## every `-s` script unless `forced = 1` (the sounds are quiet UI sounds and
## are only asked for while it is on, so the other suites' sound logs stay
## exactly as they were).

const LAYER := 11
const BAR_SECONDS := 0.7
const TICK_SECONDS := 0.35
const FADE_SECONDS := 0.25
const ICON_W := 9
const ICON_H := 9
const BAR_W := 14
const BAR_H := 3
const GAP := 1
const PAD := 3                     ## canvas px from the corner
const CHIME := "save_chime"

## palette names -> colours (assets/palette/corner_kingdoms.gpl)
const PALETTE := {
	"o": DuskColours.OUTLINE,   # outline
	"d": DuskColours.BROWN1,   # brown1
	"b": DuskColours.BROWN3,   # brown3
	"l": DuskColours.BROWN5,   # brown5
	"g": DuskColours.GOLD2,   # gold2
	"w": DuskColours.WHITE,   # white
	"k": DuskColours.GREEN5,   # green5 (the tick)
}
## The ledger: 9 x 9, a dark spine, a brown cover, a gold clasp, white pages.
const ICON := [
	"ooooooooo",
	"odllllldo",
	"odllllldo",
	"odlgggldo",
	"odlgwgldo",
	"odllllldo",
	"odwwwwwdo",
	"odbbbbbdo",
	"ooooooooo",
]
## The tick (5 x 3) drawn where the bar was.
const TICK := [
	"...kk",
	".kkk.",
	"kk...",
]

## -1 = automatic (see on()), 0 = off, 1 = on.
static var forced := -1


static func on() -> bool:
	if forced >= 0:
		return forced == 1
	var loop := Engine.get_main_loop()
	return loop == null or loop.get_script() == null


## One Control that draws the badge (kept as its own class so a draw call stays
## a single CanvasItem).
class Sketch:
	extends Control
	var icon: CanvasLayer

	func _draw() -> void:
		if icon != null:
			icon.draw_badge(self)


var main: Node = null
var sfx: Node = null
var sketch: Sketch
## "idle" / "bar" / "tick" / "fade" (or "hold" under Reduce motion).
var phase := "idle"
var t := 0.0
var progress := 0.0        ## 0..1: how full the bar is
var tick_on := false       ## the tick is showing
var alpha := 1.0


func _init() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


func _ready() -> void:
	sketch = Sketch.new()
	sketch.name = "Sketch"
	sketch.icon = self
	sketch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sketch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(sketch)


## True while the badge is on screen (bar, tick and fade).
func showing() -> bool:
	return phase != "idle"


## A save succeeded: play the chime and show the badge. Off = nothing at all.
func show_saved() -> void:
	if not on():
		return
	if sfx != null:
		sfx.play(CHIME)
	phase = "bar"
	t = 0.0
	progress = 0.0
	tick_on = false
	alpha = 1.0
	visible = true
	_redraw()


## Advance the badge by `dt` real seconds (suites drive this by hand).
func tick(dt: float) -> void:
	if phase == "idle" or dt <= 0.0:
		return
	t += dt
	if phase == "bar":
		progress = clampf(t / BAR_SECONDS, 0.0, 1.0)
		if t >= BAR_SECONDS:
			t -= BAR_SECONDS
			phase = "tick"
			tick_on = true
			progress = 1.0
	elif phase == "tick":
		if t >= TICK_SECONDS:
			t -= TICK_SECONDS
			if Look.motion():
				phase = "fade"
			else:
				phase = "hold"   # Reduce motion: no fade, same time on screen
	elif phase == "hold":
		if t >= FADE_SECONDS:
			_stop()
			return
	elif phase == "fade":
		alpha = clampf(1.0 - t / FADE_SECONDS, 0.0, 1.0)
		if t >= FADE_SECONDS:
			_stop()
			return
	_redraw()


## Hide at once (a cut / reset).
func stop() -> void:
	_stop()


func _stop() -> void:
	phase = "idle"
	t = 0.0
	progress = 0.0
	tick_on = false
	alpha = 1.0
	visible = false
	_redraw()


func _process(delta: float) -> void:
	if phase != "idle":
		tick(GameSpeed.real_delta(delta))


func _redraw() -> void:
	if sketch == null:
		return
	sketch.modulate.a = alpha
	sketch.queue_redraw()


## The badge's rect in canvas pixels (bottom-right of the map area).
func badge_rect() -> Rect2:
	var sz := Vector2(256, 256)
	if sketch != null and sketch.size.x > 0.0:
		sz = sketch.size
	var map_h := sz.y
	if main != null and is_instance_valid(main) and main.has_method("map_bottom"):
		map_h = float(main.map_bottom())
	var w := BAR_W
	var h := ICON_H + GAP + BAR_H
	return Rect2(Vector2(sz.x - w - PAD, map_h - h - PAD), Vector2(w, h))


func draw_badge(ci: CanvasItem) -> void:
	var r := badge_rect()
	var at := r.position
	for y in ICON_H:
		var row: String = ICON[y]
		for x in mini(ICON_W, row.length()):
			var ch := row[x]
			if PALETTE.has(ch):
				ci.draw_rect(Rect2(at + Vector2(x, y), Vector2(1, 1)), PALETTE[ch])
	# the progress bar: outline frame, then the fill (gold2), then the tick
	var bar := Rect2(at + Vector2(0, ICON_H + GAP), Vector2(BAR_W, BAR_H))
	ci.draw_rect(bar, PALETTE["o"])
	var fill := int(round(float(BAR_W - 2) * clampf(progress, 0.0, 1.0)))
	if fill > 0 and not tick_on:
		ci.draw_rect(Rect2(bar.position + Vector2(1, 1), Vector2(fill, BAR_H - 2)), PALETTE["g"])
	if tick_on:
		var tb := bar.position + Vector2((BAR_W - TICK[0].length()) / 2.0, 0)
		for y in TICK.size():
			var row: String = TICK[y]
			for x in row.length():
				if row[x] == "k":
					ci.draw_rect(Rect2(tb + Vector2(x, y), Vector2(1, 1)), PALETTE["k"])
