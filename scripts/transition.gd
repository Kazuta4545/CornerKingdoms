extends CanvasLayer
## Dusk A-ui (docs/LOOK_RESEARCH.md U2): the screen's pixel transitions.
## Two looks, both drawn by one tiny canvas_item shader on a full-canvas
## ColorRect (no textures, no screen read), in the palette's near-black
## `outline` (26, 20, 32):
##   dissolve  a 4 x 4 ordered-dither (Bayer) mask that fills (close) or
##             empties (open) in 16 whole-pixel steps over ~0.35 s
##   iris      a whole-pixel circle that closes on a point (close) or opens
##             from it (open) at 1 px radius steps over ~0.35 s
## The layer sits above every UI layer (layer 20: the UI is 3, the start screen
## 9, the pause menu 10, the save icon 11). While it animates, or is held
## covered between a close and the swap, its ColorRect takes the mouse, so
## nothing behind it can be clicked; the moment it ends it is hidden and
## MOUSE_FILTER_IGNORE again, so a click right after lands where it would have.
## A transition cut short (cut_short()) is hidden at once and the game is
## playable on that frame ("a transition is pending" lives in `pending_in`).
##
## On / off (the `on()` pattern of day_night.gd): ON in the real game, OFF in
## every `-s` script unless `forced = 1`. Under Look.reduce_motion (Settings >
## Graphics > Reduce motion) every transition is a cut: no cover, no frames.
## The sounds still play.
##
## A New game / Load reloads the scene (reload_current_scene), so the opening
## half runs in the new Main: `pending_in` (static, like
## StartScreenScript.started_session) says which look it plays, and the new
## Main's Transition holds itself covered (hold_covered) from its first frame
## until the world has been built, then resume_pending() opens the iris on the
## Keep (or the middle of the map).

signal finished

const LAYER := 20
const DISSOLVE_SECONDS := 0.35
const IRIS_SECONDS := 0.35
const EXIT_SECONDS := 0.3
const INK := Color(26.0 / 255.0, 20.0 / 255.0, 32.0 / 255.0, 1.0)   # palette outline
const WHOOSH := "transition_whoosh"
const NO_AT := Vector2(1e20, 1e20)   ## no point given (dissolve)

## -1 = automatic (see on()), 0 = off, 1 = on.
static var forced := -1
## Set just before the scene reloads for a New game / Load: {"kind": "iris",
## "seconds": 0.35}. {} = nothing pending.
static var pending_in: Dictionary = {}

const SHADER_CODE := """
shader_type canvas_item;
render_mode unshaded;

uniform vec4 ink : source_color = vec4(0.10196, 0.07843, 0.12549, 1.0);
uniform float progress = 0.0;   // 0 = the picture clear, 1 = all covered
uniform int mode = 0;           // 0 = 4 x 4 ordered dissolve, 1 = iris
uniform vec2 canvas = vec2(256.0, 256.0);
uniform vec2 centre = vec2(128.0, 128.0);

// 2 x 2 Bayer cell: (0,0)=0 (1,0)=2 (0,1)=3 (1,1)=1
float m2(float x, float y) {
	float a = mod(x, 2.0);
	float b = mod(y, 2.0);
	return abs(a - b) * 2.0 + b;
}

// 4 x 4 ordered dither, 0..15 (0 8 2 10 / 12 4 14 6 / 3 11 1 9 / 15 7 13 5)
float bayer4(vec2 p) {
	return 4.0 * m2(floor(p.x / 2.0), floor(p.y / 2.0)) + m2(mod(p.x, 2.0), mod(p.y, 2.0));
}

void fragment() {
	vec2 p = floor(UV * canvas);          // whole game pixels
	bool covered;
	if (progress <= 0.0) {
		covered = false;
	} else if (progress >= 1.0) {
		covered = true;
	} else if (mode == 0) {
		float lvl = floor(progress * 16.0 + 0.0001);   // 16 whole steps
		covered = bayer4(p) < lvl;
	} else {
		float max_r = length(canvas) + 1.0;
		float radius = floor((1.0 - progress) * max_r);   // whole-pixel iris
		covered = distance(p + vec2(0.5, 0.5), centre) > radius;
	}
	if (covered) {
		COLOR = ink;
	} else {
		discard;
	}
}
"""

var cover: ColorRect
var main: Node = null
var sfx: Node = null
## 0.0 = the picture clear, 1.0 = the screen covered.
var progress := 0.0
var mode := "dissolve"
var centre := Vector2.ZERO

var _shown := false
var _anim := false
var _from := 0.0
var _to := 0.0
var _t := 0.0
var _dur := DISSOLVE_SECONDS
var _next: Array[Callable] = []


static func on() -> bool:
	if forced >= 0:
		return forced == 1
	var loop := Engine.get_main_loop()
	return loop == null or loop.get_script() == null


func _init() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


func _ready() -> void:
	cover = ColorRect.new()
	cover.name = "Cover"
	cover.color = Color.WHITE
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.visible = false
	var sh := Shader.new()
	sh.code = SHADER_CODE
	var mat := ShaderMaterial.new()
	mat.shader = sh
	cover.material = mat
	add_child(cover)
	_sync()


## True while a look is playing (a tick moves it).
func is_animating() -> bool:
	return _anim


## True while the screen is covered or on its way to / from being fully covered.
func is_covering() -> bool:
	return _shown and (_anim or progress > 0.0)


## True when the cover control is taking the mouse right now.
func catches_input() -> bool:
	return cover != null and cover.visible and cover.mouse_filter == Control.MOUSE_FILTER_STOP


## Set the screen covered at once (the new Main does this in its _ready so the
## first frame of a reloaded game never flashes uncovered), then open from it.
func hold_covered(kind := "iris") -> void:
	if cover == null:
		return
	mode = kind
	progress = 1.0
	_shown = true
	_anim = false
	_sync()


## A look starts: `from` -> `to` over `seconds`. Returns false when there is
## nothing to animate (transitions off, or Reduce motion: a cut).
func play(kind: String, from: float, to: float, at := NO_AT, seconds := 0.35) -> bool:
	if not on() or not Look.motion():
		return false
	if cover == null:
		return false
	mode = kind
	if at != NO_AT:
		centre = at
	_from = clampf(from, 0.0, 1.0)
	_to = clampf(to, 0.0, 1.0)
	_t = 0.0
	_dur = maxf(seconds, 0.001)
	progress = _from
	_shown = true
	_anim = true
	_sync()
	cover.visible = true
	cover.mouse_filter = Control.MOUSE_FILTER_STOP
	return true


## Play a closing look (clear -> covered) and leave the screen covered. False =
## cut (nothing drawn).
func close(kind := "dissolve", at := NO_AT, seconds := DISSOLVE_SECONDS) -> bool:
	return play(kind, 0.0, 1.0, at, seconds)


## Play an opening look (covered -> clear). The screen must be covered (or the
## previous close is still running). False = cut.
func open(kind := "iris", at := NO_AT, seconds := IRIS_SECONDS) -> bool:
	var from := progress if _shown else 1.0
	return play(kind, from, 0.0, at, seconds)


## Play a closing look, then run `done` (a swap: reload the scene, or quit).
## Off (not Transition.on()): `done` runs at once, synchronously. Reduce motion
## or already covered: a cut, `done` runs at once. The whoosh still plays.
func close_then(kind: String, at: Vector2, seconds: float, done: Callable, sound := WHOOSH) -> void:
	if not on():
		if done.is_valid():
			done.call()
		return
	if _shown and not _anim and progress >= 1.0:
		# already covered (the start screen closed the screen): just swap
		if done.is_valid():
			done.call()
		return
	if sfx != null and sound != "":
		sfx.play(sound)
	if not Look.motion():
		_hide()
		if done.is_valid():
			done.call()
		return
	if done.is_valid():
		_next.append(done)
	play(kind, 0.0, 1.0, at, seconds)
	if not _anim:   # (play refused: nothing to wait for)
		_run_next()


## Stop at once: hidden, nothing catching input, the next frame is playable.
## A swap waiting behind the close is dropped (aborted, not run).
func cut_short() -> void:
	_anim = false
	_next.clear()
	_hide()


## Advance the running look by `dt` real seconds.
func tick(dt: float) -> void:
	if not _anim or dt <= 0.0:
		return
	_t = minf(_t + dt, _dur)
	var k := _t / _dur
	# whole-pixel steps: the dissolve has 16 dither levels, the iris 1 px radii;
	# both need the shader's progress quantized the same way for the steps to
	# be visible and the end exact.
	if mode == "dissolve":
		var lvl := floorf(k * 16.0 + 0.0001) / 16.0
		progress = lerpf(_from, _to, lvl)
	else:
		var steps := maxf(1.0, floorf(cover.size.length() + 1.0))
		var r := floorf(k * steps) / steps
		progress = lerpf(_from, _to, r)
	_sync()
	if k >= 1.0:
		progress = _to
		_anim = false
		if _to >= 1.0:
			# closed: stay covered (and keep taking input) until the swap
			_sync()
		else:
			_hide()
		finished.emit()
		_run_next()


func _process(delta: float) -> void:
	if _anim:
		tick(GameSpeed.real_delta(delta))


func _run_next() -> void:
	if _next.is_empty():
		return
	var list := _next.duplicate()
	_next.clear()
	for cb in list:
		if cb.is_valid():
			cb.call()


func _hide() -> void:
	_shown = false
	progress = 0.0
	if cover != null:
		cover.visible = false
		cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sync()


func _sync() -> void:
	visible = _shown   # the CanvasLayer itself: a hidden layer draws and takes nothing
	if cover == null:
		return
	cover.visible = _shown
	cover.mouse_filter = Control.MOUSE_FILTER_STOP if _shown else Control.MOUSE_FILTER_IGNORE
	var mat := cover.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("progress", progress)
		mat.set_shader_parameter("mode", 0 if mode == "dissolve" else 1)
		mat.set_shader_parameter("canvas", cover.size)
		mat.set_shader_parameter("centre", centre)


# --- The opening half in the new Main ---------------------------------------

## Called by the new Main in its _ready (after the pause menu is made): if a
## look is pending, hold the cover from the first frame and open it once the
## world is built. Never leaves `pending_in` behind.
func resume_pending(main_node: Node) -> void:
	main = main_node
	var p: Dictionary = pending_in
	pending_in = {}
	if not on() or p.get("kind", "") == "":
		return
	var kind: String = str(p.get("kind", "iris"))
	var secs := float(p.get("seconds", IRIS_SECONDS))
	if not Look.motion():
		_hide()   # a cut: the game is playable on the first frame
		return
	hold_covered(kind)
	_open_pending.call_deferred(kind, secs)


func _open_pending(kind: String, secs: float) -> void:
	if main != null and is_instance_valid(main):
		centre = focus_point(main)
	if sfx != null:
		sfx.play(WHOOSH)
	play(kind, 1.0, 0.0, centre, secs)
	if not _anim:
		_hide()


## Where an opening iris starts, in canvas pixels: the Keep's centre when it is
## on screen, else the middle of the map area.
func focus_point(n: Node) -> Vector2:
	var sz := Vector2(256, 256)
	if cover != null and cover.size.x > 0.0 and cover.size.y > 0.0:
		sz = cover.size
	var map_h := sz.y
	if n != null and n.has_method("map_bottom"):
		map_h = float(n.map_bottom())
	var mid := Vector2(sz.x / 2.0, map_h / 2.0)
	if n == null or not is_instance_valid(n):
		return mid
	var terr = n.get("territory")
	var model = n.get("model")
	var cam = n.get("camera")
	if terr == null or model == null or cam == null:
		return mid
	if not terr.has_keep():
		return mid
	var info: Dictionary = model.get_building(terr.keep_id())
	if info.is_empty():
		return mid
	var z := 1.0
	if cam.has_method("zoom_factor"):
		z = float(cam.zoom_factor())
	var world := (Vector2(info.origin) + Vector2(info.size) / 2.0) * 16.0
	var p: Vector2 = (world - Vector2(cam.cam)) * z
	if p.x < 0.0 or p.y < 0.0 or p.x > sz.x or p.y > map_h:
		return mid   # the Keep is off screen: open on the camera centre
	return p
