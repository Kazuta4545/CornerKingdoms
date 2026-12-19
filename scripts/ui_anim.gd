extends RefCounted
## Small, fast animations that answer the player's clicks (the polish pass's D3):
##   press / release   a 2 px press-down on a UI button, back up on the release
##   open_panel        a panel fades in over OPEN_SECONDS (no slide: a panel's
##                     place() is checked by suites, and the fade is enough)
##   throw_up          the Esc menu's panel rises from THROW_DROP px below and
##                     slightly small, 2 px past its rest and back, in 0.18 s
##   throw_down        ... and drops away in 0.12 s when it closes
##   fade_in           a tooltip fades in over TIP_SECONDS
##   pop               a stock number scales 1.2 -> 1 and flashes green / red
##   step              advances whatever is running on that control
## Every one of them does NOTHING but set the final state when Look.motion() is
## false (Settings > Graphics > Reduce motion): the UI then appears and moves
## exactly as it did before this pass. A colour flash is not motion, so pop()
## still tints a number under Reduce motion.
##
## Everything is driven by an explicit step(c, dt) (the same way economy.gd and
## carriers.gd are ticked), so a suite can advance an animation exactly instead
## of waiting for frames. The scripts that own a control call step() from their
## _process with GameSpeed.real_delta(delta): a fade keeps real seconds at any
## game speed. State lives in the control's metadata, so no dictionary has to be
## kept alive per panel:
##   ui_press   true while the button is held down
##   ui_rest    Vector2: where the control rests (the slide goes here)
##   ui_fade    {t, dur}: alpha 0 -> 1
##   ui_slide   {t, dur}: rest.y + SLIDE_PX -> rest.y
##   ui_pop     {t, dur, base, flash}: scale 1.2 -> 1 and a colour flash
##   ui_throw   {t, dur, rest, closing}: the menu panel's throw-up / drop-away
##   ui_wired   true: press/release are already connected
##   const UiAnim := preload("res://scripts/ui_anim.gd")

const PRESS_PX := 2        ## how far a button dips while it is held
const OPEN_SECONDS := 0.12 ## a panel's fade / slide
const POP_SECONDS := 0.3   ## a number's scale and flash
const POP_SCALE := 1.2
const TIP_SECONDS := 0.1   ## a tooltip's fade
## The Esc menu's pop-up (Dusk A-ui, U1): rises THROW_DROP px with a 2 px
## overshoot in THROW_SECONDS; closing drops it away in DROP_SECONDS.
const THROW_SECONDS := 0.18
const DROP_SECONDS := 0.12
const THROW_DROP := 14
const THROW_SCALE := 0.94
const THROW_OVERSHOOT := -2.0
const THROW_PEAK_AT := 0.62   ## where the rise reaches the 2 px overshoot
const THROW_SCALE_PEAK := 1.02
const COLOR_UP := DuskColours.GREEN5    ## palette green5: a gain
const COLOR_DOWN := DuskColours.RED3  ## palette red3: a loss
## The numbers are scaled, not the frame: a glyph is already drawn at a scale.
## A control whose scale is already its own (a pop) is never offset by hand.


## Press bounce: connect button_down / button_up once. Safe to call twice.
static func wire(b: Control) -> void:
	if b == null or b.has_meta("ui_wired"):
		return
	b.set_meta("ui_wired", true)
	if b.has_signal("button_down"):
		b.connect("button_down", press.bind(b))
	if b.has_signal("button_up"):
		b.connect("button_up", release.bind(b))


## The button went down: dip it PRESS_PX (whole pixels, position only, so a
## container that lays it out again does not leave it half way).
static func press(b: Control) -> void:
	if b == null or b.has_meta("ui_press") or not Look.motion():
		return
	b.set_meta("ui_press", true)
	b.position.y += PRESS_PX


## The button came up: put it back (relative, so a re-laid-out button is still
## exactly PRESS_PX up from where it is now).
static func release(b: Control) -> void:
	if b == null or not b.has_meta("ui_press"):
		return
	b.remove_meta("ui_press")
	b.position.y -= PRESS_PX


## How far the button is dipped right now (0 or PRESS_PX): suites read this.
static func offset(b: Control) -> float:
	if b == null or not b.has_meta("ui_press"):
		return 0.0
	return float(PRESS_PX)


## A panel opening: visible at once (so a click during the fade still lands),
## alpha 0 -> 1 over OPEN_SECONDS. Nothing moves, so the panel is on its
## resting rect from the first frame (where place() put it). Instant under
## Reduce motion.
static func open_panel(c: Control) -> void:
	c.visible = true
	if not Look.motion():
		c.modulate.a = 1.0
		c.remove_meta("ui_fade")
		return
	c.modulate.a = 0.0
	c.set_meta("ui_fade", {"t": 0.0, "dur": OPEN_SECONDS})


## A tooltip (the toolbar's info box, the People panel's line) fading in.
static func fade_in(c: Control) -> void:
	if c == null:
		return
	if not Look.motion():
		c.modulate.a = 1.0
		c.remove_meta("ui_fade")
		return
	c.modulate.a = 0.0
	c.set_meta("ui_fade", {"t": 0.0, "dur": TIP_SECONDS})


## The Esc menu's panel throws up: it starts THROW_DROP px below its rest place
## and THROW_SCALE small, rises with a small overshoot (THROW_OVERSHOOT px past
## rest, back) over THROW_SECONDS. The panel is at its rest place before this is
## called (show_main() has laid it out); the offset is whole pixels, position
## and scale only, so a click on a button still lands on that button as it
## moves. Instant at rest under Reduce motion.
static func throw_up(c: Control) -> void:
	if c == null:
		return
	if not Look.motion():
		stop_throw(c)
		return
	c.pivot_offset = c.size / 2.0
	var rest := throw_rest(c)
	c.set_meta("ui_throw", {"t": 0.0, "dur": THROW_SECONDS, "closing": false})
	c.position = rest + Vector2(0, THROW_DROP)
	c.scale = Vector2(THROW_SCALE, THROW_SCALE)


## Where a container puts `c` at rest: its centred place in a CenterContainer
## (worked out here, so the throw never waits for the container's own deferred
## layout and is not undone by it), else where it sits now.
static func throw_rest(c: Control) -> Vector2:
	var p := c.get_parent()
	if p is CenterContainer:
		return ((p.size - c.size) / 2.0).floor()
	return c.position


## The panel drops away when the menu closes: from where it is back down
## THROW_DROP px and slightly small over DROP_SECONDS. Instant under Reduce
## motion (back at its rest place).
static func throw_down(c: Control) -> void:
	if c == null:
		return
	if not Look.motion():
		stop_throw(c)
		return
	var rest: Vector2 = throw_rest(c)
	c.pivot_offset = c.size / 2.0
	c.position = rest
	c.scale = Vector2.ONE
	c.set_meta("ui_throw", {"t": 0.0, "dur": DROP_SECONDS, "closing": true})


## Put the panel back on its rest place at once and stop any throw.
static func stop_throw(c: Control) -> void:
	if c == null:
		return
	if c.has_meta("ui_throw"):
		c.remove_meta("ui_throw")
		c.position = throw_rest(c)
		c.scale = Vector2.ONE


## A number that jumped: scale POP_SCALE -> 1 and flash up (green) or down (red).
static func pop(c: Control, up: bool) -> void:
	if c == null:
		return
	var base: Color = c.get_theme_color("font_color")
	var flash: Color = COLOR_UP if up else COLOR_DOWN
	c.add_theme_color_override("font_color", flash)
	if not Look.motion():
		c.scale = Vector2.ONE
		return
	c.pivot_offset = c.size / 2.0
	c.scale = Vector2(POP_SCALE, POP_SCALE)
	c.set_meta("ui_pop", {"t": 0.0, "dur": POP_SECONDS, "base": base, "flash": flash})


## Advance every animation running on `c` by `dt` real seconds.
static func step(c: Control, dt: float) -> void:
	if c == null or dt <= 0.0:
		return
	if c.has_meta("ui_fade"):
		var f: Dictionary = c.get_meta("ui_fade")
		f.t = minf(float(f.t) + dt, float(f.dur))
		c.modulate.a = clampf(float(f.t) / float(f.dur), 0.0, 1.0)
		if float(f.t) >= float(f.dur):
			c.modulate.a = 1.0
			c.remove_meta("ui_fade")
		else:
			c.set_meta("ui_fade", f)
	if c.has_meta("ui_pop"):
		var p: Dictionary = c.get_meta("ui_pop")
		p.t = minf(float(p.t) + dt, float(p.dur))
		var k := float(p.t) / float(p.dur)
		c.scale = Vector2.ONE * (1.0 + (POP_SCALE - 1.0) * (1.0 - k))
		c.add_theme_color_override("font_color", p.flash)
		if float(p.t) >= float(p.dur):
			c.scale = Vector2.ONE
			# Only undo the flash if nothing else (a refresh) has changed the
			# colour under it since: the label keeps the newest base colour.
			if c.get_theme_color("font_color") == p.flash:
				c.add_theme_color_override("font_color", p.base)
			c.remove_meta("ui_pop")
		else:
			c.set_meta("ui_pop", p)
	if c.has_meta("ui_throw"):
		var w: Dictionary = c.get_meta("ui_throw")
		w.t = minf(float(w.t) + dt, float(w.dur))
		var kw := float(w.t) / float(w.dur)
		var rest: Vector2 = throw_rest(c)
		var closing := bool(w.closing)
		var off := 0.0
		var s := 1.0
		if closing:
			var e := kw * kw
			off = THROW_DROP * e
			s = 1.0 + (THROW_SCALE - 1.0) * e
		elif kw < THROW_PEAK_AT:
			var x := kw / THROW_PEAK_AT
			off = lerpf(THROW_DROP, THROW_OVERSHOOT, 1.0 - (1.0 - x) * (1.0 - x))
			s = lerpf(THROW_SCALE, THROW_SCALE_PEAK, 1.0 - (1.0 - x) * (1.0 - x))
		else:
			var x2 := (kw - THROW_PEAK_AT) / (1.0 - THROW_PEAK_AT)
			var sm := x2 * x2 * (3.0 - 2.0 * x2)
			off = lerpf(THROW_OVERSHOOT, 0.0, sm)
			s = lerpf(THROW_SCALE_PEAK, 1.0, sm)
		c.position = rest + Vector2(0, roundf(off))
		c.scale = Vector2(s, s)
		if kw >= 1.0:
			# at rest: the drop-away's last frame is hidden by its owner in the
			# same call, so the panel is left clean for the next open
			c.position = rest
			c.scale = Vector2.ONE
			c.remove_meta("ui_throw")
		else:
			c.set_meta("ui_throw", w)


## True while `c` still has something to animate (suites and _process use it).
static func animating(c: Control) -> bool:
	if c == null:
		return false
	return c.has_meta("ui_fade") or c.has_meta("ui_pop") or c.has_meta("ui_throw")
